import AppKit
import SwiftUI
import EventKit

/// Your next events from the Mac's own Calendar (iCloud, Google and Exchange accounts added there all show).
@Observable final class CalendarService {
    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let color: Color
    }
    private(set) var events: [Event] = []
    private(set) var allowed = false
    private(set) var asked = false
    private let store = EKEventStore()

    init() {
        let s = EKEventStore.authorizationStatus(for: .event)
        allowed = s == .fullAccess
        asked = s != .notDetermined
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    func request() {
        store.requestFullAccessToEvents { [weak self] ok, _ in
            DispatchQueue.main.async { self?.allowed = ok; self?.asked = true; self?.refresh() }
        }
    }

    func refresh() {
        guard allowed else { return }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: now))!
        let found = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate,
                         allDay: $0.isAllDay, color: Color(nsColor: $0.calendar.color ?? .systemBlue)) }
        if found != events { withAnimation(.smooth) { events = Array(found) } }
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
        Timer.scheduledTimer(withTimeInterval: 1200, repeats: true) { [weak self] _ in self?.refresh() }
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

struct Todo: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var done = false }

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
    private var timer: Timer?

    init() { todos = loadJSON([Todo].self, "todos.json") ?? [] }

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
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { todos.insert(Todo(text: t), at: 0) }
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
