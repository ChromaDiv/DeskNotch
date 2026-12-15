import SwiftUI
import CoreAudio
import AudioToolbox
import CoreMediaIO
import IOBluetooth
import Carbon

/// The keyboard language you're typing in, e.g. "ABC" or "Urdu".
enum InputSource {
    static var current: String? {
        guard let src = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyLocalizedName) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }
}
import EventKit
import Darwin

// MARK: volume and brightness

/// The level shown in the closed notch when volume or brightness changes.
@Observable final class LevelHUD {
    enum Kind { case volume, brightness }
    private(set) var kind: Kind = .volume
    private(set) var level: Double = 0
    private(set) var muted = false
    private(set) var visible = false
    private var hide: DispatchWorkItem?

    func show(_ k: Kind, _ value: Double, muted m: Bool = false) {
        guard Prefs.shared.levelHUD else { return }
        withAnimation(.snappy(duration: 0.18)) { kind = k; level = value; muted = m; visible = true }
        hide?.cancel()
        let w = DispatchWorkItem { [weak self] in withAnimation(.smooth) { self?.visible = false } }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
    }

    var icon: String {
        switch kind {
        case .brightness: return level < 0.35 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if muted || level == 0 { return "speaker.slash.fill" }
            return level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        }
    }
}

/// The Mac's output volume and microphone state, through Core Audio.
enum SystemAudio {
    static func device(input: Bool) -> AudioDeviceID {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }
    static let volumeAddress = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                                          mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    static let muteAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    static var volume: Float {
        get { var v = Float(0), s = UInt32(4), a = volumeAddress; AudioObjectGetPropertyData(device(input: false), &a, 0, nil, &s, &v); return v }
        set { var v = max(0, min(1, newValue)), a = volumeAddress; AudioObjectSetPropertyData(device(input: false), &a, 0, nil, 4, &v) }
    }
    static var muted: Bool {
        get { var v = UInt32(0), s = UInt32(4), a = muteAddress; AudioObjectGetPropertyData(device(input: false), &a, 0, nil, &s, &v); return v != 0 }
        set { var v = UInt32(newValue ? 1 : 0), a = muteAddress; AudioObjectSetPropertyData(device(input: false), &a, 0, nil, 4, &v) }
    }
    static var micInUse: Bool {
        var v = UInt32(0), s = UInt32(4)
        var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let d = device(input: true)
        guard d != 0, AudioObjectGetPropertyData(d, &a, 0, nil, &s, &v) == noErr else { return false }
        return v != 0
    }
}

/// The built-in display's brightness. There's no public API for it, so this uses DisplayServices, the framework
/// the brightness keys themselves use; if it's missing the brightness features quietly do nothing.
enum Brightness {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), n = UInt32(0)
        CGGetOnlineDisplayList(8, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
    static func get() -> Float? {
        guard let lib, let f = dlsym(lib, "DisplayServicesGetBrightness") else { return nil }
        var v = Float(0)
        return unsafeBitCast(f, to: Get.self)(display, &v) == 0 ? v : nil
    }
    static func set(_ v: Float) {
        guard let lib, let f = dlsym(lib, "DisplayServicesSetBrightness") else { return }
        _ = unsafeBitCast(f, to: Set.self)(display, max(0, min(1, v)))
    }
}

/// Watches volume (any source) and the brightness keys, and — with Accessibility allowed and the setting on —
/// takes over the volume and brightness keys so the Mac's own box in the middle of the screen doesn't appear.
final class LevelWatcher {
    private let hud: LevelHUD
    private var device: AudioDeviceID = 0
    private var tap: CFMachPort?
    private var lastVolume: (Float, Bool) = (-1, false)

    init(hud: LevelHUD) {
        self.hud = hud
        bind()
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in self?.bind() }
        // Without the key takeover, brightness keys still show the level in the notch (alongside the Mac's own box).
        NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { [weak self] e in
            guard self?.tap == nil, e.subtype.rawValue == 8 else { return }
            let code = (e.data1 & 0xFFFF0000) >> 16
            if code == 2 || code == 3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { if let b = Brightness.get() { hud.show(.brightness, Double(b)) } }
            }
        }
        lastVolume = (SystemAudio.volume, SystemAudio.muted)
        applyTakeover()
    }

    private func bind() {
        device = SystemAudio.device(input: false)
        for addr in [SystemAudio.volumeAddress, SystemAudio.muteAddress] {
            var a = addr
            AudioObjectAddPropertyListenerBlock(device, &a, .main) { [weak self] _, _ in self?.volumeChanged() }
        }
    }

    private func volumeChanged() {
        let now = (SystemAudio.volume, SystemAudio.muted)
        guard abs(now.0 - lastVolume.0) > 0.001 || now.1 != lastVolume.1 else { return }
        lastVolume = now
        hud.show(.volume, Double(now.0), muted: now.1)
    }

    /// Turns the key takeover on or off to match Settings. Returns false when Accessibility isn't allowed yet.
    @discardableResult func applyTakeover() -> Bool {
        if !Prefs.shared.replaceHUD || !AXIsProcessTrusted() {
            if let tap { CGEvent.tapEnable(tap: tap, enable: false); self.tap = nil }
            return !Prefs.shared.replaceHUD
        }
        guard tap == nil else { return true }
        let me = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: CGEventMask(1 << 14), // system-defined: media and brightness keys
                                callback: { _, type, event, ctx in
            let w = Unmanaged<LevelWatcher>.fromOpaque(ctx!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = w.tap { CGEvent.tapEnable(tap: t, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return w.key(event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me)
        guard let tap else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// Handles a volume or brightness key; true means it was handled and shouldn't reach the system.
    private func key(_ event: CGEvent) -> Bool {
        guard let e = NSEvent(cgEvent: event), e.subtype.rawValue == 8 else { return false }
        let code = (e.data1 & 0xFFFF0000) >> 16
        let down = (e.data1 & 0xFF00) >> 8 == 0xA
        // ⌥⇧ with a key moves in quarter steps, as on the Mac.
        let step: Float = e.modifierFlags.contains([.option, .shift]) ? 1 / 64 : 1 / 16
        switch code {
        case 0, 1: // volume up, down
            if down {
                SystemAudio.muted = false
                SystemAudio.volume = (SystemAudio.volume + (code == 0 ? step : -step) * 1.0001)
                if Prefs.shared.volumeClick { NSSound(named: "Pop")?.play() }
            }
            return true
        case 7: // mute
            if down { SystemAudio.muted.toggle() }
            return true
        case 2, 3: // brightness up, down
            guard let b = Brightness.get() else { return false }
            if down {
                Brightness.set(b + (code == 2 ? step : -step))
                hud.show(.brightness, Double(Brightness.get() ?? b))
            }
            return true
        default:
            return false
        }
    }
}

// MARK: downloads

/// Files downloading into the Downloads folder from Safari, Chrome, Edge, Brave, Arc or Firefox.
@Observable final class DownloadsWatcher {
    struct Item: Identifiable, Equatable {
        let id: URL
        let name: String
        var fraction: Double?
        var bytes: Int64
    }
    private(set) var active: [Item] = []
    var onFinish: ((URL) -> Void)?
    private let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?

    func start() {
        guard source == nil, Prefs.shared.downloads else { return }
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        s.setEventHandler { [weak self] in self?.scan() }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
        scan()
    }

    /// The finished file's name for a download in progress, or nil if `name` isn't one.
    static func finalName(_ name: String) -> String? {
        for ext in [".download", ".crdownload", ".part"] where name.hasSuffix(ext) {
            let base = String(name.dropLast(ext.count))
            return base.isEmpty || base.hasPrefix("Unconfirmed ") ? nil : base
        }
        return nil
    }

    private func scan() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        var now: [Item] = []
        for n in names {
            guard let final = Self.finalName(n) else { continue }
            let url = dir.appendingPathComponent(n)
            var item = Item(id: url, name: final, fraction: nil, bytes: 0)
            if n.hasSuffix(".download") {
                // Safari keeps its progress in the download bundle's Info.plist.
                if let d = NSDictionary(contentsOf: url.appendingPathComponent("Info.plist")),
                   let done = d["DownloadEntryProgressBytesSoFar"] as? Int64, let total = d["DownloadEntryProgressTotalToLoad"] as? Int64, total > 0 {
                    item.bytes = done; item.fraction = Double(done) / Double(total)
                }
            } else {
                item.bytes = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
            }
            now.append(item)
        }
        // A download that's gone, with its finished file in place, is done.
        for old in active where !now.contains(where: { $0.id == old.id }) {
            let done = dir.appendingPathComponent(old.name)
            if FileManager.default.fileExists(atPath: done.path) { onFinish?(done) }
        }
        if now != active { withAnimation(.snappy) { active = now } }
        // Sizes grow without the folder changing, so check every second while something is downloading.
        if now.isEmpty { timer?.invalidate(); timer = nil }
        else if timer == nil { timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.scan() }; timer?.tolerance = 0.3 }
    }
}

// MARK: screenshots

/// New screenshots and screen recordings, wherever they're saved.
final class ScreenshotWatcher {
    var onNew: ((URL) -> Void)?
    private var source: DispatchSourceFileSystemObject?
    private var seen: Set<String> = []
    private let started = Date()

    var dir: URL {
        if let p = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !p.isEmpty {
            return URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    func start() {
        guard source == nil, Prefs.shared.screenshots else { return }
        let d = dir
        seen = Set((try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? [])
        let fd = open(d.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        s.setEventHandler { [weak self] in
            // The file appears under a hidden name first and is renamed when finished.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.scan(d) }
        }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
    }

    private func scan(_ d: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []
        for n in names where !seen.contains(n) && !n.hasPrefix(".") {
            seen.insert(n)
            let url = d.appendingPathComponent(n)
            // screencapture tags what it saves; that tells screenshots apart from any other new file.
            if getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0 { onNew?(url) }
        }
    }
}

// MARK: camera, microphone, caps lock

/// Whether any app is using the camera or the microphone, for the privacy dots beside the pill.
@Observable final class PrivacyWatcher {
    private(set) var camera = false
    private(set) var mic = false
    private(set) var capsLock = false
    var onCapsLock: ((Bool) -> Void)?
    private var ticks = 0

    init() {
        capsLock = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.tick() }.tolerance = 0.1
    }

    private func tick() {
        let caps = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
        if caps != capsLock { capsLock = caps; if Prefs.shared.capsLockAlert { onCapsLock?(caps) } }
        ticks += 1
        guard ticks % 7 == 0 else { return } // about every two seconds
        guard Prefs.shared.privacyDots else { if camera || mic { camera = false; mic = false }; return }
        let cam = Self.cameraInUse(), m = SystemAudio.micInUse
        if cam != camera || m != mic { withAnimation(.snappy) { camera = cam; mic = m } }
    }

    static func cameraInUse() -> Bool {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                          mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                          mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size = UInt32(0)
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used = UInt32(0)
        CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, size, &used, &ids)
        a.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return ids.contains { id in
            var on = UInt32(0), got = UInt32(0)
            return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &got, &on) == 0 && on != 0
        }
    }
}

// MARK: bluetooth

/// Says when headphones and other Bluetooth devices connect or disconnect.
final class BluetoothWatcher: NSObject {
    var onChange: ((String, Bool) -> Void)?
    private var note: IOBluetoothUserNotification?
    private let started = Date()
    private var alreadyOn: Set<String> = []

    func start() {
        guard note == nil, Prefs.shared.bluetoothAlert else { return }
        alreadyOn = Set((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).filter { $0.isConnected() }.compactMap(\.addressString))
        note = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }

    @objc private func connected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        // Devices already connected are reported (sometimes several seconds) after launch; don't announce those.
        if Date().timeIntervalSince(started) > 3, !alreadyOn.contains(device.addressString ?? "") { onChange?(device.name ?? "Device", true) }
        alreadyOn.remove(device.addressString ?? "")
    }

    @objc private func disconnected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        n.unregister()
        onChange?(device.name ?? "Device", false)
    }

    static func icon(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") || n.contains("headphone") || n.contains("buds") || n.contains("wh-") { return "headphones" }
        if n.contains("keyboard") { return "keyboard" }
        if n.contains("mouse") { return "computermouse" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        return "dot.radiowaves.left.and.right"
    }
}

// MARK: stopwatch and timer

/// A stopwatch and a plain countdown timer, beside the focus timer.
@Observable final class ClockService {
    private(set) var swStart: Date?
    private(set) var swBanked: Double = 0
    private(set) var timerEnd: Date?
    private(set) var timerPaused: Double?
    private(set) var timerTotal: Double = 0
    var onTimerDone: (() -> Void)?
    private var fire: Timer?

    var stopwatchRunning: Bool { swStart != nil }
    func elapsed(at d: Date) -> Double { swBanked + (swStart.map { d.timeIntervalSince($0) } ?? 0) }
    func toggleStopwatch() {
        withAnimation(.snappy) {
            if let s = swStart { swBanked += Date().timeIntervalSince(s); swStart = nil } else { swStart = Date() }
        }
    }
    func resetStopwatch() { withAnimation(.snappy) { swStart = nil; swBanked = 0 } }

    var timerRunning: Bool { timerEnd != nil }
    var timerSet: Bool { timerEnd != nil || timerPaused != nil }
    func timerLeft(at d: Date) -> Double { timerEnd.map { max(0, $0.timeIntervalSince(d)) } ?? timerPaused ?? 0 }
    func startTimer(minutes: Double) {
        timerTotal = minutes * 60
        run(timerTotal)
    }
    func toggleTimer() {
        if timerEnd != nil { timerPaused = timerLeft(at: Date()); fire?.invalidate(); withAnimation(.snappy) { timerEnd = nil } }
        else if let p = timerPaused { run(p) }
    }
    func cancelTimer() { fire?.invalidate(); withAnimation(.snappy) { timerEnd = nil; timerPaused = nil } }
    private func run(_ seconds: Double) {
        fire?.invalidate()
        timerPaused = nil
        withAnimation(.snappy) { timerEnd = Date().addingTimeInterval(seconds) }
        fire = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            NSSound(named: "Glass")?.play()
            withAnimation(.snappy) { self?.timerEnd = nil }
            self?.onTimerDone?()
        }
    }
}

// MARK: shortcuts and reminders

/// Your Shortcuts, run with the `shortcuts` tool that ships with macOS.
@Observable final class ShortcutsService {
    private(set) var names: [String] = []
    private(set) var running: String?

    func load() {
        DispatchQueue.global(qos: .utility).async {
            let out = Self.run(["list"]) ?? ""
            let list = out.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            DispatchQueue.main.async { self.names = list }
        }
    }

    func run(_ name: String, done: @escaping (Bool) -> Void) {
        withAnimation(.snappy) { running = name }
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = Self.run(["run", name]) != nil
            DispatchQueue.main.async { withAnimation(.snappy) { self.running = nil }; done(ok) }
        }
    }

    private static func run(_ args: [String]) -> String? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = args
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}

/// Apple Reminders that are due today or have no date, to tick off from the notch.
@Observable final class RemindersService {
    struct Item: Identifiable, Equatable { let id: String; let title: String; let color: Color; let due: Date? }
    private(set) var items: [Item] = []
    private(set) var allowed = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    private let store = EKEventStore()

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.refresh() }
        refresh()
    }

    func requestAccess() {
        store.requestFullAccessToReminders { ok, _ in
            DispatchQueue.main.async { self.allowed = ok; self.refresh() }
        }
    }

    func refresh() {
        guard allowed else { return }
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { found in
            let list = (found ?? [])
                .filter { $0.dueDateComponents?.date.map { $0 < end } ?? true }
                .sorted { ($0.dueDateComponents?.date ?? .distantFuture) < ($1.dueDateComponents?.date ?? .distantFuture) }
                .prefix(12)
                .map { Item(id: $0.calendarItemIdentifier, title: $0.title ?? "Reminder", color: Color(nsColor: $0.calendar.color ?? .systemOrange),
                            due: $0.dueDateComponents?.date) }
            DispatchQueue.main.async { if list != self.items { withAnimation(.smooth) { self.items = list } } }
        }
    }

    func complete(_ item: Item) {
        guard let r = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        r.isCompleted = true
        try? store.save(r, commit: true)
        withAnimation(.snappy) { items.removeAll { $0.id == item.id } }
    }
}

// MARK: system stats

/// CPU, memory and network use, sampled every two seconds while the Tools page is open.
@Observable final class StatsService {
    private(set) var cpu: Double = 0
    private(set) var memory: Double = 0
    private(set) var memoryUsedGB: Double = 0
    private(set) var down: Double = 0
    private(set) var up: Double = 0
    private var lastCPU: [(UInt64, UInt64)] = []
    private var lastNet: (UInt64, UInt64, Date)?
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
        timer?.tolerance = 0.4
    }
    func stop() { timer?.invalidate(); timer = nil }

    private func sample() {
        // CPU: busy time over total time since the last sample, across all cores.
        var count = mach_msg_type_number_t(0), info: processor_info_array_t?, cpus = natural_t(0)
        if host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpus, &info, &count) == KERN_SUCCESS, let info {
            var now: [(UInt64, UInt64)] = []
            for i in 0..<Int(cpus) {
                let b = Int(CPU_STATE_MAX) * i
                let user = UInt64(info[b + Int(CPU_STATE_USER)]), sys = UInt64(info[b + Int(CPU_STATE_SYSTEM)])
                let nice = UInt64(info[b + Int(CPU_STATE_NICE)]), idle = UInt64(info[b + Int(CPU_STATE_IDLE)])
                now.append((user + sys + nice, user + sys + nice + idle))
            }
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(count) * MemoryLayout<integer_t>.size))
            if lastCPU.count == now.count {
                let busy = zip(now, lastCPU).reduce(0.0) { $0 + Double($1.0.0 &- $1.1.0) }
                let all = zip(now, lastCPU).reduce(0.0) { $0 + Double($1.0.1 &- $1.1.1) }
                cpu = all > 0 ? busy / all : 0
            }
            lastCPU = now
        }
        // Memory: app, wired and compressed pages, as Activity Monitor's "Memory Used".
        var vm = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &vm) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        if ok == KERN_SUCCESS {
            let page = Double(vm_kernel_page_size)
            let used = Double(UInt64(vm.internal_page_count) - UInt64(vm.purgeable_count) + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
            memoryUsedGB = used / 1_073_741_824
            memory = used / Double(ProcessInfo.processInfo.physicalMemory)
        }
        // Network: bytes in and out on all interfaces except loopback.
        var ifs: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifs) == 0, let first = ifs {
            var rx: UInt64 = 0, tx: UInt64 = 0
            var p: UnsafeMutablePointer<ifaddrs>? = first
            while let a = p {
                if let addr = a.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                   !String(cString: a.pointee.ifa_name).hasPrefix("lo"), let data = a.pointee.ifa_data {
                    let d = data.assumingMemoryBound(to: if_data.self).pointee
                    rx += UInt64(d.ifi_ibytes); tx += UInt64(d.ifi_obytes)
                }
                p = a.pointee.ifa_next
            }
            freeifaddrs(ifs)
            let now = Date()
            if let (r, t, d) = lastNet, now > d, rx >= r, tx >= t {
                down = Double(rx - r) / now.timeIntervalSince(d); up = Double(tx - t) / now.timeIntervalSince(d)
            }
            lastNet = (rx, tx, now)
        }
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .binary) + "/s"
    }
}

// MARK: meetings

extension CalendarService.Event {
    /// A Zoom, Meet, Teams or Webex link from the event's URL, location or notes.
    static func meetingLink(_ e: EKEvent) -> URL? {
        if let u = e.url, isMeeting(u.absoluteString) { return u }
        for text in [e.location, e.notes].compactMap({ $0 }) {
            if let r = text.range(of: #"https://[^\s<>"']*(zoom\.us/(j|my|w)|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|facetime\.apple\.com)[^\s<>"']*"#,
                                  options: .regularExpression) {
                return URL(string: String(text[r]))
            }
        }
        return nil
    }
    private static func isMeeting(_ s: String) -> Bool {
        ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com"].contains { s.contains($0) }
    }
}
