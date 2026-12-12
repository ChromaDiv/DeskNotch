// DeskNotch's now-playing reader: what any app is playing (Chrome, Safari, VLC...), as Control Centre shows it.
//
// macOS only answers MediaRemote (a private framework) for Apple's own programs, so DeskNotch runs the system's
// /usr/bin/perl, which loads this library and calls desknotch_stream(). It prints one JSON line per change to
// stdout and reads commands ("toggle", "next", "previous", "seek 12.5") from stdin; it exits when stdin closes,
// so it never outlives DeskNotch. Built by build-app.sh into DeskNotch.app/Contents/Resources.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetBoolFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef NSString *(*ClientStringFn)(id);
typedef void (*RegisterFn)(dispatch_queue_t);
typedef Boolean (*SendFn)(int, NSDictionary *);
typedef void (*SetTimeFn)(double);

static GetInfoFn getInfo;
static GetBoolFn getPlaying;
static GetClientFn getClient;
static ClientStringFn clientBundle, clientParent;
static SendFn sendCommand;
static SetTimeFn setElapsed;
static dispatch_queue_t q;
static NSUInteger lastArtHash;
static NSData *lastLine;

static void emit(void) {
    getInfo(q, ^(NSDictionary *info) {
        getPlaying(q, ^(Boolean playing) {
            getClient(q, ^(id client) {
                NSMutableDictionary *o = [NSMutableDictionary dictionary];
                NSString *bundle = client && clientParent ? clientParent(client) : nil;
                if (!bundle.length && client && clientBundle) bundle = clientBundle(client);
                o[@"bundle"] = bundle ?: @"";
                o[@"playing"] = @(playing);
                o[@"title"] = info[@"kMRMediaRemoteNowPlayingInfoTitle"] ?: @"";
                o[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
                o[@"album"] = info[@"kMRMediaRemoteNowPlayingInfoAlbum"] ?: @"";
                o[@"duration"] = info[@"kMRMediaRemoteNowPlayingInfoDuration"] ?: @0;
                o[@"elapsed"] = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] ?: @0;
                o[@"rate"] = info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] ?: @(playing ? 1 : 0);
                NSDate *at = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                o[@"timestamp"] = @((at ?: [NSDate date]).timeIntervalSince1970);
                // Artwork only when it changes: it is the bulk of each line.
                NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                NSUInteger h = art ? art.hash ^ art.length : 0;
                if (h != lastArtHash) { o[@"artwork"] = art ? [art base64EncodedStringWithOptions:0] : @""; lastArtHash = h; }
                NSData *json = [NSJSONSerialization dataWithJSONObject:o options:NSJSONWritingSortedKeys error:nil];
                // macOS sends several notifications per change: skip lines identical to the last one.
                if (!json || (!o[@"artwork"] && [json isEqualToData:lastLine])) return;
                lastLine = json;
                fwrite(json.bytes, 1, json.length, stdout);
                fputc('\n', stdout);
                fflush(stdout);
            });
        });
    });
}

static void readCommands(void) {
    char line[256];
    while (fgets(line, sizeof line, stdin)) {
        NSString *c = [[NSString stringWithUTF8String:line] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        // MRMediaRemoteCommand: 2 toggle play/pause, 4 next track, 5 previous track.
        if ([c isEqualToString:@"toggle"]) sendCommand(2, nil);
        else if ([c isEqualToString:@"next"]) sendCommand(4, nil);
        else if ([c isEqualToString:@"previous"]) sendCommand(5, nil);
        else if ([c hasPrefix:@"seek "] && setElapsed) setElapsed([[c substringFromIndex:5] doubleValue]);
        else if ([c isEqualToString:@"get"]) { lastLine = nil; emit(); }
    }
    exit(0); // DeskNotch quit or restarted
}

void desknotch_stream(void) {
    void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!mr) { fprintf(stderr, "no MediaRemote\n"); exit(1); }
    getInfo = (GetInfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
    getPlaying = (GetBoolFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    getClient = (GetClientFn)dlsym(mr, "MRMediaRemoteGetNowPlayingClient");
    clientBundle = (ClientStringFn)dlsym(mr, "MRNowPlayingClientGetBundleIdentifier");
    clientParent = (ClientStringFn)dlsym(mr, "MRNowPlayingClientGetParentAppBundleIdentifier");
    sendCommand = (SendFn)dlsym(mr, "MRMediaRemoteSendCommand");
    setElapsed = (SetTimeFn)dlsym(mr, "MRMediaRemoteSetElapsedTime");
    RegisterFn reg = (RegisterFn)dlsym(mr, "MRMediaRemoteRegisterForNowPlayingNotifications");
    if (!getInfo || !getPlaying || !getClient || !sendCommand || !reg) { fprintf(stderr, "MediaRemote symbols missing\n"); exit(1); }

    q = dispatch_queue_create("desknotch.nowplaying", DISPATCH_QUEUE_SERIAL);
    reg(q);
    for (NSString *n in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                          @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                          @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"]) {
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *note) { emit(); }];
    }
    emit();
    [NSThread detachNewThreadWithBlock:^{ readCommands(); }];
    CFRunLoopRun();
}
