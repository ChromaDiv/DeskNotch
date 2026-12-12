import AppKit

/// What any app is playing (Chrome, Safari, VLC...), as Control Centre shows it. macOS answers MediaRemote only
/// for Apple's own programs, so this runs the system perl with DeskNotch's small reader library
/// (helper/nowplaying.m, in Resources), which streams one JSON line per change and takes commands on stdin.
final class SystemNowPlaying {
    struct State: Equatable {
        var bundle: String
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var playing: Bool
        /// Where the song was at `at`, moving at `rate` while playing.
        var elapsed: Double
        var rate: Double
        var at: Date

        func position(at date: Date) -> Double {
            let p = playing ? elapsed + date.timeIntervalSince(at) * (rate == 0 ? 1 : rate) : elapsed
            return duration > 0 ? min(max(0, p), duration) : max(0, p)
        }

        /// One line from the reader; artwork comes separately, only when it changes.
        static func parse(_ line: Data) -> (State, artwork: Data??)? {
            guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return nil }
            let num = { (k: String) in (o[k] as? NSNumber)?.doubleValue ?? 0 }
            let s = State(bundle: o["bundle"] as? String ?? "", title: o["title"] as? String ?? "", artist: o["artist"] as? String ?? "",
                          album: o["album"] as? String ?? "", duration: num("duration"), playing: (o["playing"] as? NSNumber)?.boolValue ?? false,
                          elapsed: num("elapsed"), rate: num("rate"), at: Date(timeIntervalSince1970: num("timestamp")))
            // nil: unchanged; .some(nil): the song has no artwork; .some(data): new artwork.
            let art: Data?? = (o["artwork"] as? String).map { $0.isEmpty ? nil : Data(base64Encoded: $0) }
            return (s, art)
        }
    }

    private(set) var state: State?
    private(set) var artwork: NSImage?
    var onChange: () -> Void = {}
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var restarts = 0

    init() { start() }

    private func start() {
        guard let lib = Bundle.main.url(forResource: "nowplaying", withExtension: "dylib") else { return } // not in a dev `swift run`
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", """
            use DynaLoader; my $l = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            my $f = DynaLoader::dl_find_symbol($l, "desknotch_stream") or die "no symbol";
            DynaLoader::dl_install_xsub("main::stream", $f); stream();
            """, lib.path]
        let out = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard !d.isEmpty else { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.received(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.process = nil; self.input = nil
                // A crash or a macOS change: try again a few times, slower each time, then give up quietly.
                guard self.restarts < 5 else { return }
                self.restarts += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(self.restarts * 3)) { self.start() }
            }
        }
        do { try p.run() } catch { return }
        process = p
        input = inp.fileHandleForWriting
    }

    private func received(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard let (s, art) = State.parse(Data(line)) else { continue }
            restarts = 0
            if let art { artwork = art.flatMap(NSImage.init(data:)) }
            state = s.title.isEmpty ? nil : s
            onChange()
        }
    }

    func send(_ command: String) { try? input?.write(contentsOf: Data((command + "\n").utf8)) }

    deinit { process?.terminate() }
}
