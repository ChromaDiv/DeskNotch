import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case home, shelf, clipboard, ask, focus
    var id: String { rawValue }
    var title: String { ["home": "Home", "shelf": "Shelf", "clipboard": "Clipboard", "ask": "Ask", "focus": "Focus"][rawValue]! }
    var icon: String {
        switch self {
        case .home: "house.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .ask: "sparkles"
        case .focus: "timer"
        }
    }
    /// The open notch's height for this tab, below the top bar.
    var bodyHeight: CGFloat {
        switch self {
        case .home: 176
        case .shelf: 150
        case .clipboard: 236
        case .ask: 250
        case .focus: 190
        }
    }
}

/// What the closed notch shows on either side of the camera.
enum Activity: Equatable { case none, music, timer }

@Observable final class NotchModel {
    var expanded = false
    var tab: Tab = .home
    /// The camera housing, or the tab drawn in its place on screens without one.
    var notch = CGSize(width: 190, height: 32)
    var hasNotch = false
    var dropTargeted = false
    /// Bumped to put the cursor in the Ask field.
    var focusAsk = 0
    /// Brief message in the closed notch's right ear ("Copied", "Added to Shelf").
    var toast: String?

    let music = MusicService()
    let lyrics = LyricsService()
    let shelf = Shelf()
    let clipboard = ClipboardHistory()
    let ask = AskService()
    let calendar = CalendarService()
    let weather = WeatherService()
    let focus = FocusService()

    static let earWidth: CGFloat = 38
    static let openWidth: CGFloat = 660
    static let barHeight: CGFloat = 34

    var activity: Activity {
        if focus.running { return .timer }
        if music.track != nil && music.playing { return .music }
        return .none
    }

    var closedSize: CGSize {
        let extra: CGFloat = (activity == .none && toast == nil) ? 0 : Self.earWidth * 2 + 12
        return CGSize(width: notch.width + extra, height: notch.height)
    }

    var openSize: CGSize { CGSize(width: Self.openWidth, height: max(notch.height, Self.barHeight) + tab.bodyHeight) }

    var size: CGSize { expanded ? openSize : closedSize }

    func flash(_ text: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { if self?.toast == text { self?.toast = nil } }
        }
    }
}
