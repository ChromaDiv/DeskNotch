import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case home, today, shelf, clipboard, ask, focus
    var id: String { rawValue }
    var title: String { ["home": "Home", "today": "Today", "shelf": "Shelf", "clipboard": "Clipboard", "ask": "Ask", "focus": "Focus"][rawValue]! }
    var icon: String {
        switch self {
        case .home: "house.fill"
        case .today: "sun.horizon.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .ask: "sparkles"
        case .focus: "timer"
        }
    }
    /// The open notch's height for this tab, below the top bar.
    var bodyHeight: CGFloat {
        switch self {
        case .home: 182
        case .today: 160
        case .shelf: 150
        case .clipboard: 236
        case .ask: 250
        case .focus: 148
        }
    }
}

/// What the closed notch shows on either side of the camera.
enum Activity: Equatable { case none, music, timer }

struct Toast: Equatable { var text: String; var icon: String }

@Observable final class NotchModel {
    var expanded = false
    var tab: Tab = .home
    /// +1 when moving to a later page, -1 to an earlier one: pages slide in from that side.
    var direction: CGFloat = 1
    /// Rubber-band nudge when swiping past the first or last page.
    var bounce: CGFloat = 0
    /// The camera housing, or the tab drawn in its place on screens without one.
    var notch = CGSize(width: 190, height: 32)
    var hasNotch = false
    var dropTargeted = false
    /// Bumped to put the cursor in the Ask field.
    var focusAsk = 0
    /// Brief message beside the closed notch ("Copied", "Asr", "Drink water").
    var toast: Toast?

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

    static let barHeight: CGFloat = 34
    static let floatInset: CGFloat = 8
    static let maxWidth: CGFloat = 660
    var openWidth: CGFloat { Self.maxWidth }
    /// The camera housing, or on screens without one the pill, at the width chosen in Settings.
    var closedBase: CGFloat { hasNotch ? notch.width : Prefs.shared.width.points }

    var activity: Activity {
        if focus.running { return .timer }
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
        case .time, .date, .water: true
        }
    }

    /// Width of each side of the closed notch, beside the camera.
    var earWidth: CGFloat {
        if hasNotch { return 0 } // On a MacBook's camera notch the closed notch stays exactly the notch's size.
        if toast != nil { return 96 }
        switch activity {
        case .music: return 40
        case .timer: return 48
        case .none: return widgetsShown ? 60 : 0
        }
    }

    var closedSize: CGSize { CGSize(width: closedBase + earWidth * 2, height: notch.height) }

    /// Each page is as tall as what's on it: Home without lyrics, a short clipboard, an empty Ask and a single
    /// row of shelf files all take less room, and grow as they fill.
    var bodyHeight: CGFloat {
        switch tab {
        case .home: return lyrics.lines.isEmpty || !Prefs.shared.showLyrics ? 128 : 162
        case .clipboard: return min(232, 82 + CGFloat(max(2, min(clipboard.clips.count, 5))) * 34)
        case .ask: return ask.messages.isEmpty && ask.error == nil ? 142 : 250
        case .shelf: return shelf.items.count > 6 ? 250 : 150
        default: return tab.bodyHeight
        }
    }

    var openSize: CGSize {
        CGSize(width: openWidth, height: max(notch.height, Self.barHeight) + bodyHeight + (Prefs.shared.style.floats ? Self.floatInset : 0))
    }

    var size: CGSize { expanded ? openSize : closedSize }

    func flash(_ text: String, icon: String = "checkmark.circle.fill", for seconds: Double = 1.6) {
        let t = Toast(text: text, icon: icon)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { if self?.toast == t { self?.toast = nil } }
        }
    }

    /// Moves to the page `step` away (swipes, the wheel); past either end it just bounces.
    func page(_ step: Int) {
        let all = Tab.allCases
        let i = all.firstIndex(of: tab)! + step
        guard all.indices.contains(i) else {
            withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { bounce = CGFloat(-step) * 18 }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.12)) { bounce = 0 }
            return
        }
        go(all[i])
    }

    func go(_ t: Tab) {
        guard t != tab else { return }
        direction = Tab.allCases.firstIndex(of: t)! > Tab.allCases.firstIndex(of: tab)! ? 1 : -1
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { tab = t }
    }
}
