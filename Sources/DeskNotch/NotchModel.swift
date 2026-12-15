import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case home, day, today, water, shelf, clipboard, ask, focus, tools, mirror
    var id: String { rawValue }
    var title: String {
        ["home": "Music", "day": "Today", "today": "Prayer", "water": "Water", "shelf": "Shelf", "clipboard": "Clipboard", "ask": "Ask", "focus": "Focus",
         "tools": "Tools", "mirror": "Mirror"][rawValue]!
    }
    var icon: String {
        switch self {
        case .home: "music.note"
        case .day: "calendar"
        case .today: "moon.stars.fill"
        case .water: "drop.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .ask: "sparkles"
        case .focus: "timer"
        case .tools: "square.grid.2x2.fill"
        case .mirror: "web.camera.fill"
        }
    }
    /// Each page's own colour: its icon in the page bar and in Settings.
    var color: Color {
        switch self {
        case .home: .pink
        case .day: .orange
        case .today: .green
        case .water: .cyan
        case .shelf: .brown
        case .clipboard: .gray
        case .ask: .indigo
        case .focus: .red
        case .tools: .blue
        case .mirror: .purple
        }
    }
}

/// The app's motion, in one place. Quick and nearly bounce-free: opening reaches full size in about a quarter
/// of a second with the content fading in just behind it; pages cross-fade with a short drift.
enum Motion {
    static let touch = Animation.spring(response: 0.24, dampingFraction: 0.7)
    static let open = Animation.spring(response: 0.3, dampingFraction: 0.86)
    /// Closing: a quick glide down to the pill that never overshoots.
    static let close = Animation.spring(response: 0.3, dampingFraction: 0.95)
    /// Page changes: short and well damped, so a swipe feels immediate.
    static let page = Animation.spring(response: 0.3, dampingFraction: 0.9)
    static let settle = Animation.spring(response: 0.32, dampingFraction: 0.62)
}

/// Offset, blur, scale and fade together: content seems to move through depth, not just slide.
struct Depth: ViewModifier {
    var x: CGFloat = 0, blur: CGFloat = 0, scale: CGFloat = 1, opacity: Double = 1
    func body(content: Content) -> some View {
        content.scaleEffect(scale, anchor: .top).offset(x: x).blur(radius: blur).opacity(opacity)
    }
}

extension AnyTransition {
    static func depth(x: CGFloat = 0, blur: CGFloat, scale: CGFloat, opacity: Double = 0) -> AnyTransition {
        .modifier(active: Depth(x: x, blur: blur, scale: scale, opacity: opacity), identity: Depth())
    }
}

/// What the closed notch shows on either side of the camera.
enum Activity: Equatable { case none, music, timer, meeting, download, level }

struct Toast: Equatable { var text: String; var icon: String; var image: NSImage? = nil }

@Observable final class NotchModel {
    var expanded = false
    /// The pointer has just reached the closed pill: it swells a little, as if pressed, before opening.
    var touched = false
    var tab: Tab = .home
    /// +1 when moving to a later page, -1 to an earlier one: pages slide in from that side.
    var direction: CGFloat = 1
    /// How far a new page slides in: a little for a click, further after a swipe so it carries on the motion.
    var travel: CGFloat = 14
    /// Rubber-band nudge when swiping past the first or last page.
    var bounce: CGFloat = 0
    /// How far the page follows your fingers during a sideways swipe, before it turns.
    var drag: CGFloat = 0
    /// The camera housing, or the tab drawn in its place on screens without one.
    var notch = CGSize(width: 190, height: 32)
    var hasNotch = false
    var dropTargeted = false
    /// Bumped to put the cursor in the Ask field.
    var focusAsk = 0
    /// Brief message beside the closed notch ("Copied", "Asr", "Drink water").
    var toast: Toast?
    /// The pages switched on in Settings, in order; never empty.
    var tabs: [Tab] {
        let on = Tab.allCases.filter { !Prefs.shared.hiddenTabs.contains($0.rawValue) && ($0 != .today || Prefs.shared.prayers) }
        return on.isEmpty ? [.home] : on
    }
    /// Focus page: 0 focus timer, 1 countdown timer, 2 stopwatch.
    var clockMode = 0

    let music = MusicService()
    let lyrics = LyricsService()
    let shelf = Shelf()
    let clipboard = ClipboardHistory()
    let ask = AskService()
    let calendar = CalendarService()
    let weather = WeatherService()
    let focus = FocusService()
    let prayer = PrayerService()
    let water = WaterService()
    let level = LevelHUD()
    let downloads = DownloadsWatcher()
    let privacy = PrivacyWatcher()
    let clocks = ClockService()
    let shortcuts = ShortcutsService()
    let reminders = RemindersService()
    let stats = StatsService()

    static let barHeight: CGFloat = 34
    static let floatInset: CGFloat = 8
    /// The page dots under every page.
    static let dotsHeight: CGFloat = 36
    static let maxWidth: CGFloat = 520
    var openWidth: CGFloat { Self.maxWidth }
    /// The camera housing, or on screens without one the pill, at the width chosen in Settings.
    var closedBase: CGFloat { hugsCamera ? notch.width : Prefs.shared.width.points }
    /// The Notch shape on a MacBook wraps the camera housing; the Pill floats clear of it, just below.
    var hugsCamera: Bool { hasNotch && !Prefs.shared.style.floats }
    /// Closed, at rest and tucked just inside a MacBook's camera notch.
    var hidesInCamera: Bool { hugsCamera && !touched && earWidth == 0 }
    var pillBelowCamera: Bool { hasNotch && Prefs.shared.style.floats }
    /// Space above a floating pill: a small gap, plus the camera housing on a MacBook.
    var floatGap: CGFloat { Prefs.shared.style.floats ? (hasNotch ? notch.height + 6 : 6) : 0 }
    /// Height of the open notch's title bar; it must clear the camera only when it wraps it.
    var topBar: CGFloat { pillBelowCamera ? Self.barHeight : max(notch.height, Self.barHeight) }

    var activity: Activity {
        if level.visible { return .level }
        if focus.running || clocks.timerRunning || clocks.stopwatchRunning { return .timer }
        if Prefs.shared.meetingPill && calendar.soon != nil { return .meeting }
        if !downloads.active.isEmpty { return .download }
        if music.track != nil && music.playing { return .music }
        return .none
    }

    var widgetsShown: Bool { hasContent(Prefs.shared.leftWidget) || hasContent(Prefs.shared.rightWidget) }

    /// Whether a widget has anything to show right now, so the pill doesn't keep room for an empty one.
    func hasContent(_ w: Widget) -> Bool {
        switch w {
        case .none: false
        case .weather: weather.temp != nil
        case .prayer: Prefs.shared.prayers && !prayer.today.isEmpty
        case .event: calendar.events.contains { !$0.allDay }
        case .battery: Battery.read() != nil
        case .time, .date, .water, .moon: true
        }
    }

    /// Width of each side of the closed notch, beside the camera.
    var earWidth: CGFloat {
        // Around a MacBook's camera, the sides appear only for something live (music, timers, alerts); at rest it hides.
        if hugsCamera && toast == nil && activity == .none { return 0 }
        if let toast {
            // Wide enough for the alert's text (a reminder must be readable), from 96 up to 200 a side.
            let w = (toast.text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .semibold)]).width
            return min(200, max(96, ceil(w) + 26))
        }
        switch activity {
        case .music: return 40
        case .timer: return 52
        case .meeting: return 64
        case .download: return 56
        case .level: return 64
        case .none: return widgetsShown ? 60 : (privacyDot ? 16 : 0)
        }
    }

    var privacyDot: Bool { Prefs.shared.privacyDots && (privacy.camera || privacy.mic) }

    var closedSize: CGSize {
        // Wrapping the camera, sit a touch inside the hardware notch so light themes never peek out around its edges.
        let inset: CGFloat = hidesInCamera ? 1 : 0
        return CGSize(width: closedBase - inset * 8 + earWidth * 2 + (touched ? 14 : 0), height: (pillBelowCamera ? 30 : notch.height) - inset * 2 + (touched ? 4 : 0))
    }

    /// Every page shares one height, so the notch keeps still as you move between pages. Short pages sit centred;
    /// long ones (clipboard, Ask, shelf, shortcuts) scroll inside it.
    static let pageHeight: CGFloat = 160
    var bodyHeight: CGFloat { Self.pageHeight }

    var openSize: CGSize {
        CGSize(width: openWidth, height: topBar + bodyHeight + Self.dotsHeight + (Prefs.shared.style.floats ? Self.floatInset : 0))
    }

    var size: CGSize { expanded ? openSize : closedSize }

    func flash(_ text: String, icon: String = "checkmark.circle.fill", image: NSImage? = nil, for seconds: Double = 1.6) {
        let t = Toast(text: text, icon: icon, image: image)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { if self?.toast == t { self?.toast = nil } }
        }
    }

    /// Moves to the page `step` away (swipes, the wheel); past either end it just bounces.
    func canPage(_ step: Int) -> Bool {
        guard let here = tabs.firstIndex(of: tab) else { return false }
        return tabs.indices.contains(here + step)
    }

    func page(_ step: Int, travel: CGFloat = 14) {
        let all = tabs
        guard let here = all.firstIndex(of: tab) else { go(all[0]); return }
        let i = here + step
        guard all.indices.contains(i) else {
            withAnimation(.spring(response: 0.16, dampingFraction: 0.7)) { bounce = CGFloat(-step) * 22; drag = 0 }
            withAnimation(Motion.settle.delay(0.1)) { bounce = 0 }
            return
        }
        go(all[i], travel: travel)
    }

    func go(_ t: Tab, travel: CGFloat = 14) {
        guard t != tab else { return }
        self.travel = travel
        direction = (Tab.allCases.firstIndex(of: t)! > Tab.allCases.firstIndex(of: tab)!) ? 1 : -1
        withAnimation(Motion.page) { tab = t; drag = 0 }
    }
}
