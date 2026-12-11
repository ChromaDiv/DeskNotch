import AppKit
import SwiftUI
import CoreImage
import CryptoKit

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var key: String { "\(artist)\u{1}\(title)" }
}

enum Player: String { case music = "Music", spotify = "Spotify"
    var bundleID: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
}

/// Now playing in Music or Spotify, read with AppleScript. Updates arrive instantly from the players' own
/// change notifications; the position is extrapolated between checks so the progress bar and lyrics run smoothly.
@Observable final class MusicService {
    private(set) var player: Player?
    private(set) var track: Track?
    private(set) var playing = false
    private(set) var artwork: NSImage?
    /// The artwork's average colour, for the glow and the "From artwork" accent.
    private(set) var tint: Color = .white
    private var position: Double = 0
    private var positionAt = Date()
    private let queue = DispatchQueue(label: "desknotch.music")
    private var scripts: [String: NSAppleScript] = [:]
    private var timer: Timer?

    init() {
        let dnc = DistributedNotificationCenter.default()
        for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    func position(at date: Date) -> Double {
        guard let track else { return 0 }
        return min(track.duration, playing ? position + date.timeIntervalSince(positionAt) : position)
    }

    private func running(_ p: Player) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty }

    func refresh() {
        // Never launch a player by asking it something: only talk to ones already open.
        let candidates = [Player.spotify, .music].filter(running)
        queue.async { [weak self] in
            guard let self else { return }
            var best: (Player, [String])?
            for p in candidates {
                guard let fields = self.state(p) else { continue }
                if fields[0] == "playing" { best = (p, fields); break }
                if best == nil { best = (p, fields) }
            }
            DispatchQueue.main.async { self.apply(best) }
        }
    }

    private func apply(_ result: (Player, [String])?) {
        guard let (p, f) = result, f.count >= 6 else {
            if track != nil { withAnimation(.smooth) { track = nil; playing = false; artwork = nil } }
            return
        }
        let num = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = num(f[4])
        if p == .spotify { duration /= 1000 }
        let t = Track(title: f[1], artist: f[2], album: f[3], duration: duration)
        let changed = t.key != track?.key
        withAnimation(.smooth(duration: 0.35)) {
            player = p
            track = t
            playing = f[0] == "playing"
        }
        position = num(f[5]); positionAt = Date()
        if changed { loadArtwork(p, url: f.count > 6 ? f[6] : "") }
    }

    private func state(_ p: Player) -> [String]? {
        let src = p == .music ? """
        tell application "Music"
          if player state is stopped then return "stopped"
          set t to current track
          return (player state as string) & "\n" & name of t & "\n" & artist of t & "\n" & album of t & "\n" & (duration of t as string) & "\n" & (player position as string)
        end tell
        """ : """
        tell application "Spotify"
          if player state is stopped then return "stopped"
          set t to current track
          return (player state as string) & "\n" & name of t & "\n" & artist of t & "\n" & album of t & "\n" & (duration of t as string) & "\n" & (player position as string) & "\n" & artwork url of t
        end tell
        """
        guard let out = run(src)?.stringValue, out != "stopped" else { return nil }
        return out.components(separatedBy: "\n")
    }

    @discardableResult private func run(_ src: String) -> NSAppleEventDescriptor? {
        let s = scripts[src] ?? NSAppleScript(source: src)!
        scripts[src] = s
        var err: NSDictionary?
        return s.executeAndReturnError(&err)
    }

    private func loadArtwork(_ p: Player, url: String) {
        if p == .spotify, let u = URL(string: url) {
            URLSession.shared.dataTask(with: u) { [weak self] data, _, _ in
                if let data, let img = NSImage(data: data) { DispatchQueue.main.async { self?.setArtwork(img) } }
            }.resume()
        } else {
            queue.async { [weak self] in
                guard let data = self?.run("tell application \"Music\" to get data of artwork 1 of current track")?.data,
                      let img = NSImage(data: data) else { DispatchQueue.main.async { self?.setArtwork(nil) }; return }
                DispatchQueue.main.async { self?.setArtwork(img) }
            }
        }
    }

    private func setArtwork(_ img: NSImage?) {
        withAnimation(.smooth(duration: 0.4)) {
            artwork = img
            tint = img.flatMap(averageColor) ?? .white
        }
    }

    // MARK: controls

    private func command(_ c: String) {
        guard let p = player else { return }
        if c == "playpause" { withAnimation(.snappy) { playing.toggle() }; position = position(at: Date()); positionAt = Date() }
        queue.async { [weak self] in
            self?.run("tell application \"\(p.rawValue)\" to \(c)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.refresh() }
        }
    }
    func playPause() { command("playpause") }
    func next() { command("next track") }
    func previous() { command("previous track") }
    func seek(_ seconds: Double) {
        position = seconds; positionAt = Date()
        command("set player position to \(String(format: "%.2f", seconds))")
    }
    func openPlayer() {
        let id = (player ?? .music).bundleID
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

/// The average colour of an image, lifted so it glows on black.
func averageColor(_ image: NSImage) -> Color? {
    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let ci = CIImage(cgImage: cg)
    guard let f = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)]),
          let out = f.outputImage else { return nil }
    var px = [UInt8](repeating: 0, count: 4)
    CIContext(options: [.workingColorSpace: NSNull()]).render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
    let c = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
    let hsb = c.usingColorSpace(.deviceRGB)!
    return Color(hue: Double(hsb.hueComponent), saturation: min(1, Double(hsb.saturationComponent) * 1.3), brightness: max(0.75, Double(hsb.brightnessComponent)))
}

/// Time-synced lyrics from LRCLIB (free, no key), cached on disk per song.
@Observable final class LyricsService {
    struct Line: Equatable { var time: Double; var text: String }
    private(set) var lines: [Line] = []
    private(set) var key = ""
    private var task: Task<Void, Never>?

    func load(_ track: Track?) {
        guard let track, track.key != key else { if track == nil { key = ""; lines = [] }; return }
        key = track.key
        lines = []
        task?.cancel()
        let cache = supportDir.appendingPathComponent("lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let file = cache.appendingPathComponent(SHA256.hash(data: Data(track.key.utf8)).prefix(10).map { String(format: "%02x", $0) }.joined() + ".lrc")
        if let text = try? String(contentsOf: file, encoding: .utf8) { lines = Self.parse(text); return }
        task = Task { [weak self] in
            var c = URLComponents(string: "https://lrclib.net/api/get")!
            c.queryItems = [.init(name: "track_name", value: track.title), .init(name: "artist_name", value: track.artist),
                            .init(name: "album_name", value: track.album), .init(name: "duration", value: String(Int(track.duration.rounded())))]
            var req = URLRequest(url: c.url!, timeoutInterval: 8)
            req.setValue("DeskNotch 1.0 (https://mymaclab.com)", forHTTPHeaderField: "User-Agent")
            var synced = ""
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                synced = json["syncedLyrics"] as? String ?? ""
            }
            guard !Task.isCancelled else { return }
            try? synced.write(to: file, atomically: true, encoding: .utf8) // an empty file remembers "no lyrics"
            let parsed = Self.parse(synced)
            await MainActor.run { if self?.key == track.key { self?.lines = parsed } }
        }
    }

    /// "[01:02.50] words" lines, several stamps allowed per line; blank lines kept as pauses.
    static func parse(_ lrc: String) -> [Line] {
        let stamp = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var out: [Line] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let ms = stamp.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = ms.last else { continue }
            let text = ns.substring(from: last.range.upperBound).trimmingCharacters(in: .whitespaces)
            for m in ms {
                let t = Double(ns.substring(with: m.range(at: 1)))! * 60 + Double(ns.substring(with: m.range(at: 2)))!
                out.append(Line(time: t, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    func index(at t: Double) -> Int? { lines.lastIndex { $0.time <= t + 0.15 } }
}
