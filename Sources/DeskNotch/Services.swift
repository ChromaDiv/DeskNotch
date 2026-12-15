import AppKit
import SwiftUI
import EventKit
import IOKit.ps
import Vision

/// Your next events from the Mac's own Calendar (iCloud, Google and Exchange accounts added there all show).
@Observable final class CalendarService {
    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let color: Color
        var link: URL? = nil
    }
    private(set) var events: [Event] = []
    /// Days of the shown month that have something on them.
    private(set) var busyDays: Set<Int> = []
    private(set) var month = Calendar.current.dateInterval(of: .month, for: Date())!
    var onSoon: ((Event) -> Void)?
    private var told: Set<String> = []
    private(set) var allowed = false
    private(set) var asked = false
    private let store = EKEventStore()

    init() {
        let s = EKEventStore.authorizationStatus(for: .event)
        allowed = s == .fullAccess
        asked = s != .notDetermined
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }.tolerance = 30
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.remind() }.tolerance = 5
        refresh()
    }

    /// Mentions each event once, a few minutes before it starts.
    /// Updated every 20 seconds so "starting soon" re-evaluates.
    private(set) var now = Date()

    /// The meeting about to start (10 minutes before) or just started (5 minutes after).
    var soon: Event? {
        events.first { !$0.allDay && $0.start.timeIntervalSince(now) <= 600 && now.timeIntervalSince($0.start) <= 300 }
    }

    private func remind() {
        now = Date()
        let lead = Double(Prefs.shared.eventAlert) * 60
        guard allowed, lead > 0 else { return }
        let now = Date()
        for e in events where !e.allDay && e.start > now && e.start.timeIntervalSince(now) <= lead && !told.contains(e.id + e.start.description) {
            told.insert(e.id + e.start.description)
            onSoon?(e)
        }
    }

    func showMonth(_ step: Int) {
        let cal = Calendar.current
        let base = step == 0 ? Date() : cal.date(byAdding: .month, value: step, to: month.start)!
        withAnimation(.snappy) { month = cal.dateInterval(of: .month, for: base)! }
        loadMonth()
    }

    private func loadMonth() {
        guard allowed else { return }
        let cal = Calendar.current
        let days = store.events(matching: store.predicateForEvents(withStart: month.start, end: month.end, calendars: nil))
            .flatMap { e -> [Int] in
                var out: [Int] = []
                var d = max(cal.startOfDay(for: e.startDate), month.start)
                while d < min(e.endDate, month.end) { out.append(cal.component(.day, from: d)); d = cal.date(byAdding: .day, value: 1, to: d)! }
                return out
            }
        busyDays = Set(days)
    }

    func request() {
        store.requestFullAccessToEvents { [weak self] ok, _ in
            DispatchQueue.main.async { self?.allowed = ok; self?.asked = true; self?.refresh() }
        }
    }

    func refresh() {
        guard allowed else { return }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: now))!
        let found = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate,
                         allDay: $0.isAllDay, color: Color(nsColor: $0.calendar.color ?? .systemBlue), link: Event.meetingLink($0)) }
        if found != events { withAnimation(.smooth) { events = Array(found) } }
        loadMonth()
    }

    func openCalendar() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) }
}

/// Weather for your city from Open-Meteo (free, no key, no account), every 20 minutes.
@Observable final class WeatherService {
    struct Place: Identifiable, Hashable { let id: Int; let name: String; let region: String; let lat: Double; let lon: Double }
    private(set) var temp: Double?
    private(set) var high: Double?
    private(set) var low: Double?
    private(set) var code = 0
    private(set) var isDay = true

    init() {
        Timer.scheduledTimer(withTimeInterval: 1200, repeats: true) { [weak self] _ in self?.refresh() }.tolerance = 120
        refresh()
    }

    func refresh() {
        let p = Prefs.shared
        guard !p.city.isEmpty else { return }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(p.lat)&longitude=\(p.lon)&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1")!
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = j["current"] as? [String: Any], let daily = j["daily"] as? [String: Any] else { return }
            await MainActor.run {
                withAnimation(.smooth) {
                    self?.temp = cur["temperature_2m"] as? Double
                    self?.code = cur["weather_code"] as? Int ?? 0
                    self?.isDay = (cur["is_day"] as? Int ?? 1) == 1
                    self?.high = (daily["temperature_2m_max"] as? [Double])?.first
                    self?.low = (daily["temperature_2m_min"] as? [Double])?.first
                }
            }
        }
    }

    static func search(_ name: String) async -> [Place] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: name), .init(name: "count", value: "6")]
        guard let (data, _) = try? await URLSession.shared.data(from: c.url!),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = j["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { r in
            guard let id = r["id"] as? Int, let n = r["name"] as? String, let la = r["latitude"] as? Double, let lo = r["longitude"] as? Double else { return nil }
            let region = [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            return Place(id: id, name: n, region: region, lat: la, lon: lo)
        }
    }

    /// WMO weather codes as SF Symbols.
    var symbol: String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
    var summary: String {
        switch code {
        case 0: "Clear"
        case 1, 2: "Partly cloudy"
        case 3: "Cloudy"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 61...67, 80...82: "Rain"
        case 71...77, 85, 86: "Snow"
        case 95...99: "Thunderstorm"
        default: "—"
        }
    }
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID(); var text: String; var done = false
    /// When to remind you, if the to-do named a time ("at 5pm", "in 20 min", "tomorrow 9am").
    var due: Date? = nil
    var alerted: Bool? = nil

    /// "Call Ali at 5pm" → ("Call Ali", today 17:00). A time already past today means tomorrow.
    static func parse(_ text: String, now: Date = Date()) -> (text: String, due: Date?) {
        var t = text.trimmingCharacters(in: .whitespaces)
        let ns = t as NSString
        // "in 20 min", "in 2 hours", "in 90m": NSDataDetector doesn't read these.
        let rel = try! NSRegularExpression(pattern: #"\s*\bin\s+(\d+)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\b"#, options: .caseInsensitive)
        if let r = rel.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) {
            let n = Double(ns.substring(with: r.range(at: 1)))!
            let unit = ns.substring(with: r.range(at: 2)).lowercased()
            t = ns.replacingCharacters(in: r.range, with: "").trimmingCharacters(in: .whitespaces)
            return (t.isEmpty ? text : t, now.addingTimeInterval(n * (unit.hasPrefix("h") ? 3600 : 60)))
        }
        let detector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        guard let m = detector.matches(in: t, range: NSRange(location: 0, length: ns.length)).last, var date = m.date else { return (t, nil) }
        if date <= now, Calendar.current.isDate(date, inSameDayAs: now) { date = Calendar.current.date(byAdding: .day, value: 1, to: date)! }
        guard date > now else { return (t, nil) }
        let rest = ns.replacingCharacters(in: m.range, with: "")
            .replacingOccurrences(of: #"\s+(at|on|by)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        return (rest.isEmpty ? t : rest, date)
    }
}

/// A focus timer (Pomodoro) that counts down in the closed notch, and a short to-do list.
@Observable final class FocusService {
    enum Phase: String { case focus = "Focus", rest = "Break" }
    private(set) var phase: Phase = .focus
    private(set) var running = false
    private(set) var end: Date?
    private(set) var paused: Double?
    private(set) var sessionsToday = 0
    var todos: [Todo] = [] { didSet { saveJSON(todos, "todos.json") } }
    var onFinish: (() -> Void)?
    /// A to-do's time came.
    var onDue: ((Todo) -> Void)?
    private var timer: Timer?

    init() {
        todos = loadJSON([Todo].self, "todos.json") ?? []
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.checkDue() }.tolerance = 3
    }

    private func checkDue() {
        let now = Date()
        for i in todos.indices where !todos[i].done && todos[i].alerted != true {
            guard let due = todos[i].due, due <= now else { continue }
            todos[i].alerted = true
            onDue?(todos[i])
        }
    }

    var total: Double { Double(phase == .focus ? Prefs.shared.focusMinutes : Prefs.shared.breakMinutes) * 60 }

    func remaining(at date: Date) -> Double {
        if let end { return max(0, end.timeIntervalSince(date)) }
        return paused ?? total
    }

    func startPause() {
        if running {
            paused = remaining(at: Date()); end = nil; timer?.invalidate()
            withAnimation(.snappy) { running = false }
        } else {
            let left = paused ?? total
            end = Date().addingTimeInterval(left); paused = nil
            timer = Timer.scheduledTimer(withTimeInterval: left, repeats: false) { [weak self] _ in self?.finish() }
            withAnimation(.snappy) { running = true }
        }
    }

    func reset() { timer?.invalidate(); end = nil; paused = nil; withAnimation(.snappy) { running = false } }

    func skip() { timer?.invalidate(); end = nil; paused = nil; withAnimation(.snappy) { running = false; phase = phase == .focus ? .rest : .focus } }

    private func finish() {
        NSSound(named: phase == .focus ? "Glass" : "Hero")?.play()
        if phase == .focus { sessionsToday += 1 }
        end = nil; paused = nil
        withAnimation(.snappy) { running = false; phase = phase == .focus ? .rest : .focus }
        onFinish?()
    }

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        let (title, due) = Todo.parse(t)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { todos.insert(Todo(text: title, due: due), at: 0) }
    }
    func toggle(_ t: Todo) {
        guard let i = todos.firstIndex(of: t) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            todos[i].done.toggle()
            // Done items sink below the open ones.
            todos.sort { !$0.done && $1.done }
        }
    }
    func remove(_ t: Todo) { withAnimation(.snappy) { todos.removeAll { $0.id == t.id } } }
}

/// Today's and tomorrow's prayer times for your city from Aladhan (free, no key), with an alert at each one.
@Observable final class PrayerService {
    struct Time: Identifiable, Equatable { var id: String { name + date.description }; let name: String; let date: Date }
    static let names = ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"]
    private(set) var times: [Time] = []
    var onPrayer: ((String) -> Void)?
    private var alarm: Timer?

    init() {
        refresh()
        // Fetch again just after midnight and every few hours (travel, a changed city).
        Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { [weak self] _ in self?.refresh() }.tolerance = 600
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
    }

    var today: [Time] { times.filter { Calendar.current.isDateInToday($0.date) } }

    /// The next prayer (Sunrise is shown but isn't a prayer, so it's skipped).
    func next(after now: Date) -> Time? { times.first { $0.date > now && $0.name != "Sunrise" } }

    func refresh() {
        let p = Prefs.shared
        guard p.prayers, !p.city.isEmpty else { times = []; return }
        let days = [Date(), Calendar.current.date(byAdding: .day, value: 1, to: Date())!]
        Task { [weak self] in
            var all: [Time] = []
            for day in days {
                let ds = day.formatted(.verbatim("\(day: .twoDigits)-\(month: .twoDigits)-\(year: .defaultDigits)", timeZone: .current, calendar: .current))
                let url = URL(string: "https://api.aladhan.com/v1/timings/\(ds)?latitude=\(p.lat)&longitude=\(p.lon)&method=\(p.prayerMethod)&school=\(p.hanafiAsr ? 1 : 0)")!
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let t = (j["data"] as? [String: Any])?["timings"] as? [String: String] else { continue }
                all += Self.parse(t, on: day)
            }
            await MainActor.run { self?.set(all) }
        }
    }

    /// "05:34" (or "05:34 (PKT)") on the given day.
    static func parse(_ timings: [String: String], on day: Date) -> [Time] {
        names.compactMap { n in
            guard let raw = timings[n]?.prefix(5), raw.count == 5, let h = Int(raw.prefix(2)), let m = Int(raw.suffix(2)) else { return nil }
            return Time(name: n, date: Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)!)
        }
    }

    private func set(_ all: [Time]) {
        withAnimation(.smooth) { times = all.sorted { $0.date < $1.date } }
        alarm?.invalidate()
        guard Prefs.shared.prayerAlerts, let n = next(after: Date()) else { return }
        alarm = Timer(fire: n.date, interval: 0, repeats: false) { [weak self] _ in
            self?.onPrayer?(n.name)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.set(self?.times ?? []) }
        }
        RunLoop.main.add(alarm!, forMode: .common)
    }
}

/// Glasses of water today, with an optional reminder between 8 am and 10 pm.
@Observable final class WaterService {
    private(set) var count = 0
    private(set) var last = Date()
    var onRemind: (() -> Void)?
    /// When the next reminder is due, if reminders are on and the goal isn't met.
    var nextReminder: Date? {
        let every = Prefs.shared.waterEvery
        guard every > 0, count < Prefs.shared.waterGoal else { return nil }
        return max(Date(), last.addingTimeInterval(Double(every) * 60))
    }
    private let d = UserDefaults.standard

    init() {
        if let day = d.object(forKey: "waterDay") as? Date, Calendar.current.isDateInToday(day) { count = d.integer(forKey: "waterCount") }
        last = d.object(forKey: "waterLast") as? Date ?? Date()
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }.tolerance = 10
    }

    func add(_ n: Int = 1) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { count = max(0, count + n) }
        if n > 0 { last = Date() }
        d.set(count, forKey: "waterCount"); d.set(Date(), forKey: "waterDay"); d.set(last, forKey: "waterLast")
    }

    private func tick() {
        if let day = d.object(forKey: "waterDay") as? Date, !Calendar.current.isDateInToday(day), count > 0 {
            count = 0; d.set(0, forKey: "waterCount"); d.set(Date(), forKey: "waterDay")
        }
        let every = Prefs.shared.waterEvery
        let hour = Calendar.current.component(.hour, from: Date())
        guard every > 0, (8..<22).contains(hour), count < Prefs.shared.waterGoal,
              Date().timeIntervalSince(last) >= Double(every) * 60 else { return }
        last = Date()
        onRemind?()
    }
}

/// The Mac's battery, if it has one.
enum Battery {
    /// Calls back (on the main thread) when the charger is plugged in or out.
    static func watch(_ changed: @escaping (Int, Bool) -> Void) {
        var last = read()?.charging
        let box = Unmanaged.passRetained(Callback { if let b = read(), b.charging != last { last = b.charging; changed(b.percent, b.charging) } })
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            Unmanaged<Callback>.fromOpaque(ctx!).takeUnretainedValue().run()
        }, box.toOpaque())?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        }
    }
    private final class Callback { let run: () -> Void; init(_ r: @escaping () -> Void) { run = r } }

    static func read() -> (percent: Int, charging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  let cap = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (cap * 100 / max, d[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }
}

/// Drag over any part of the screen and its text is copied: macOS's own screenshot picker, then on-device
/// text recognition (Vision). Nothing leaves the Mac.
enum TextGrab {
    static func run(done: @escaping (String?) -> Void) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("desknotch-grab-\(UUID().uuidString).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-x", file.path]
        p.terminationHandler = { _ in
            defer { try? FileManager.default.removeItem(at: file) }
            guard let img = NSImage(contentsOf: file), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                DispatchQueue.main.async { done(nil) }; return
            }
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = true
            req.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(cgImage: cg).perform([req])
            let text = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            DispatchQueue.main.async {
                if !text.isEmpty { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
                done(text.isEmpty ? "" : text)
            }
        }
        try? p.run()
    }
}
