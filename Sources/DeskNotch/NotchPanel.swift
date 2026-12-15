import AppKit
import SwiftUI
import Carbon.HIToolbox

/// A borderless panel above the menu bar that can take typing without activating DeskNotch,
/// so the app you were in stays in front.
final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// Glass and frosted surfaces draw faded in a window that isn't key. These two internal AppKit checks decide
    /// that look; answering yes keeps the notch at its best without taking the keyboard from your app.
    /// shortcut: private AppKit methods; if a macOS update drops them the themes just look faded until clicked.
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    /// Whether you're typing in it: something unsent in a text field. (The panel is key whenever it's open,
    /// so being key alone means nothing.)
    var hasKeyboard: Bool { isKeyWindow && !((firstResponder as? NSTextView)?.string.isEmpty ?? true) }
}

/// Clicks land on the notch's buttons straight away, without a first click just to activate the panel.
final class NotchHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Places the panel at the top of the notched screen, opens it when the pointer arrives or files are dragged
/// near it, and closes it when the pointer leaves or you click elsewhere.
final class NotchController {
    let model = NotchModel()
    private let panel = NotchPanel()
    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var openWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var dragCount = NSPasteboard(name: .drag).changeCount
    private var dragging = false
    private var hotKeys: [HotKey] = []
    private var swipe: CGFloat = 0
    private var swipeUsed = false
    private var swipeSpeed: CGFloat = 0
    private var swipePast = false
    private var lastWheel = Date.distantPast
    /// Keeps the notch open while set (screenshots and demos through the scripting hook).
    private var holdUntil = Date.distantPast
    private let prefs = Prefs.shared
    private(set) var levels: LevelWatcher!
    private let screenshots = ScreenshotWatcher()
    private let bluetooth = BluetoothWatcher()
    private var pull: CGFloat = 0
    /// Opened with the Ask shortcut: stays open until you close it, wherever the pointer is.
    private var askSession = false

    static let margin: CGFloat = 24 // room for the shadow around the open notch

    init() {
        let host = NotchHost(rootView: NotchRoot(close: { [weak self] in self?.close() })
            .environment(model).environment(prefs))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] e in self?.pointer(e) } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] e in self?.pointer(e); return e } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.model.expanded, !self.openRect.contains(NSEvent.mouseLocation) else { return }
            self.close()
        } as Any)
        // ⌃⌥Space: ask, translate or work something out from anywhere.
        hotKeys.append(HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey)) { [weak self] in self?.toggleAsk() })
        // ⌃⌥O: copy the text in any part of the screen.
        hotKeys.append(HotKey(keyCode: UInt32(kVK_ANSI_O), modifiers: UInt32(controlKey | optionKey)) { [weak self] in self?.grabText() })
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in self?.scroll(e) ?? e } as Any)
        model.focus.onFinish = { [weak self] in self?.peek(.focus) }
        model.prayer.onPrayer = { [weak self] name in
            NSSound(named: "Submarine")?.play()
            self?.model.flash(name, icon: "moon.stars.fill", for: 12)
        }
        model.focus.onDue = { [weak self] t in
            NSSound(named: "Tink")?.play()
            self?.model.flash(t.text, icon: "checklist", for: 12)
        }
        // Switching keyboard language (ABC, Urdu...) shows which one you're now typing in.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"), object: nil, queue: .main) { [weak self] _ in
            guard Prefs.shared.inputSourceAlert, let name = InputSource.current else { return }
            self?.model.flash(name, icon: "keyboard", for: 1.4)
        }
        model.water.onRemind = { [weak self] in self?.model.flash("Drink water", icon: "drop.fill", for: 8) }
        model.calendar.onSoon = { [weak self] e in
            let mins = max(1, Int((e.start.timeIntervalSinceNow / 60).rounded()))
            NSSound(named: "Tink")?.play()
            self?.model.flash("\(e.title) · \(mins) min", icon: "calendar", for: 10)
        }
        Battery.watch { [weak self] percent, charging in
            guard Prefs.shared.chargingAlert else { return }
            self?.model.flash(charging ? "Charging \(percent)%" : "On battery \(percent)%", icon: charging ? "bolt.fill" : "battery.75percent", for: 3)
        }
        levels = LevelWatcher(hud: model.level)
        model.downloads.onFinish = { [weak self] url in
            guard let self, self.prefs.downloads else { return }
            self.model.shelf.add([url])
            self.model.flash(url.lastPathComponent, icon: "arrow.down.circle.fill", image: NSWorkspace.shared.icon(forFile: url.path), for: 4)
        }
        model.downloads.start()
        screenshots.onNew = { [weak self] url in
            guard let self, self.prefs.screenshots else { return }
            self.model.shelf.add([url])
            let isMovie = ["mov", "mp4"].contains(url.pathExtension.lowercased())
            self.model.flash(isMovie ? "Recording on Shelf" : "Screenshot on Shelf", icon: isMovie ? "record.circle" : "camera.viewfinder",
                             image: isMovie ? nil : NSImage(contentsOf: url), for: 4)
        }
        screenshots.start()
        model.privacy.onCapsLock = { [weak self] on in self?.model.flash(on ? "Caps Lock on" : "Caps Lock off", icon: on ? "capslock.fill" : "capslock", for: 1.4) }
        bluetooth.onChange = { [weak self] name, connected in
            guard Prefs.shared.bluetoothAlert else { return }
            self?.model.flash(connected ? "\(name)" : "\(name) off", icon: BluetoothWatcher.icon(name), for: 3)
        }
        bluetooth.start()
        model.clocks.onTimerDone = { [weak self] in
            self?.model.flash("Timer done", icon: "bell.fill", for: 6)
        }
        // A downward swipe on the closed pill opens it; an upward swipe on the top bar closes it.
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] e in self?.pullGesture(e) } as Any)
        // ⌘1–⌘8 jump to a page, ⌘← and ⌘→ step through them.
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.model.expanded, e.window === self.panel, e.modifierFlags.contains(.command) else { return e }
            if let n = Int(e.charactersIgnoringModifiers ?? ""), (1...self.model.tabs.count).contains(n) { self.model.go(self.model.tabs[n - 1]); return nil }
            if e.keyCode == UInt16(kVK_RightArrow) { self.model.page(1); return nil }
            if e.keyCode == UInt16(kVK_LeftArrow) { self.model.page(-1); return nil }
            return e
        } as Any)
        // Scripting: `notifyutil`-style posts open a tab or close, e.g. for Shortcuts or testing.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.mymaclab.desknotch.open"), object: nil, queue: .main) { [weak self] n in
            switch n.object as? String {
            case "hold": self?.holdUntil = Date().addingTimeInterval(8)
            case "settings": AppDelegate.shared.showSettings()
            case let o? where o.hasPrefix("settings:"): AppDelegate.shared.showSettings(tab: String(o.dropFirst(9)))
            case "next": self?.model.page(1)
            case "previous": self?.model.page(-1)
            case let name?: if let t = Tab(rawValue: name) { self?.open(t) }
            default: self?.close()
            }
        }
    }

    /// The screen with a camera notch if there is one, else the main screen.
    private func place() {
        let s = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        screen = s
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            model.hasNotch = true
            model.notch = CGSize(width: s.frame.width - l.width - r.width, height: s.safeAreaInsets.top)
        } else {
            model.hasNotch = false
            let bar = s.frame.maxY - s.visibleFrame.maxY
            model.notch = CGSize(width: 190, height: bar > 10 && bar < 60 ? bar : 30)
        }
        // Room around the open notch for its shadow to fade out completely; too little cuts it off in a hard line.
        let shadowRoom: CGFloat = 90
        let w = NotchModel.maxWidth + shadowRoom * 2
        let h = model.notch.height + NotchModel.barHeight + NotchModel.pageHeight + NotchModel.dotsHeight + NotchModel.floatInset + 6 + shadowRoom
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true)
    }

    // MARK: hit areas, in screen points

    private func rect(_ size: CGSize, pad: CGFloat) -> NSRect {
        guard let s = screen else { return .zero }
        let floatGap = model.floatGap
        return NSRect(x: s.frame.midX - size.width / 2, y: s.frame.maxY - size.height - floatGap, width: size.width, height: size.height + floatGap)
            .insetBy(dx: -pad, dy: -pad)
    }
    private var closedRect: NSRect { rect(model.closedSize, pad: 6) }
    private var openRect: NSRect { rect(model.openSize, pad: 14) }

    private func pointer(_ e: NSEvent) {
        let p = NSEvent.mouseLocation
        if e.type == .leftMouseUp { dragging = false; return }
        if e.type == .leftMouseDragged, !dragging {
            let c = NSPasteboard(name: .drag).changeCount
            if c != dragCount { dragCount = c; dragging = true }
        }
        if !model.expanded {
            // Files dragged toward the notch open the Shelf to drop them in.
            let target = dragging ? closedRect.insetBy(dx: -70, dy: -40) : closedRect
            if target.contains(p) {
                if openWork == nil {
                    touch(true)
                    let w = DispatchWorkItem { [weak self] in self?.open(self?.dragging == true ? .shelf : nil) }
                    openWork = w
                    // Long enough for the swell to register, short enough to feel instant.
                    DispatchQueue.main.asyncAfter(deadline: .now() + (dragging ? 0 : max(prefs.openDelay, 0.12)), execute: w)
                }
            } else if openWork != nil {
                openWork?.cancel(); openWork = nil
                touch(false)
            }
        } else {
            let keep = panel.hasKeyboard || askSession || model.ask.streaming || dragging || holdUntil > Date()
            if openRect.contains(p) || keep { closeWork?.cancel(); closeWork = nil }
            else if closeWork == nil {
                let w = DispatchWorkItem { [weak self] in self?.close() }
                closeWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: w) // a moment of grace for a pointer that slips out
            }
        }
    }

    private func touch(_ on: Bool) {
        guard model.touched != on else { return }
        if on && prefs.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        withAnimation(on ? Motion.touch : Motion.close) { model.touched = on }
    }

    func open(_ tab: Tab? = nil) {
        openWork = nil
        closeWork?.cancel(); closeWork = nil
        guard !model.expanded || tab != nil else { return }
        panel.ignoresMouseEvents = false
        if prefs.haptics && !model.expanded && !model.touched { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        // A page switched off in Settings isn't shown on hover; shortcuts (⌃⌥Space, alerts) still open theirs.
        if tab == nil && !model.tabs.contains(model.tab) { model.tab = model.tabs[0] }
        withAnimation(Motion.open) {
            if let tab { model.tab = tab }
            model.expanded = true
            model.touched = false
        }
    }

    func close() {
        closeWork = nil; openWork?.cancel(); openWork = nil
        guard model.expanded else { return }
        askSession = false
        withAnimation(Motion.close) { model.expanded = false; model.drag = 0 }
        panel.ignoresMouseEvents = true
        // If you typed in it, hand the keyboard back to your app, once the close animation has finished (doing it
        // now hides the window mid-close).
        if panel.isKeyWindow {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, !self.model.expanded, self.panel.isKeyWindow else { return }
                self.panel.orderOut(nil); self.panel.orderFrontRegardless()
            }
        }
    }

    func toggleAsk() {
        if model.expanded && model.tab == .ask && askSession { close(); return }
        open(.ask)
        askSession = true
        panel.makeKey()
        model.focusAsk += 1
    }

    func toggle() { model.expanded ? close() : open() }

    /// Starts whatever was just switched on in Settings → Live.
    func applyLive() {
        model.downloads.start()
        screenshots.start()
        bluetooth.start()
        levels.applyTakeover()
    }

    func grabText() {
        close()
        TextGrab.run { [weak self] text in
            guard let text else { return } // cancelled with Esc
            if text.isEmpty { self?.model.flash("No text found", icon: "text.viewfinder") }
            else { self?.model.flash("Text copied", icon: "text.viewfinder") }
        }
    }

    /// Two-finger swipes left and right turn pages (one page per swipe); a mouse wheel over the top bar does too.
    /// Vertical scrolling inside lists is left alone.
    /// Opens on a two-finger pull down over the closed pill, closes on a push up over the open one's top bar.
    private func pullGesture(_ e: NSEvent) {
        guard e.hasPreciseScrollingDeltas, abs(e.scrollingDeltaY) > abs(e.scrollingDeltaX) else { return }
        if e.phase == .began { pull = 0 }
        let p = NSEvent.mouseLocation
        // Fingers moving down, whichever way scrolling is set.
        let down = e.isDirectionInvertedFromDevice ? e.scrollingDeltaY : -e.scrollingDeltaY
        pull += down
        if !model.expanded, closedRect.insetBy(dx: -10, dy: -6).contains(p), pull > 24 { pull = 0; open() }
        else if model.expanded, p.y > openRect.maxY - 14 - NotchModel.barHeight - 8, pull < -30 { pull = 0; close() }
    }

    /// How far a two-finger swipe must go (in scroll points) for letting go to turn the page.
    static let turnAt: CGFloat = 60

    private func scroll(_ e: NSEvent) -> NSEvent? {
        if e.window === panel, abs(e.scrollingDeltaY) > abs(e.scrollingDeltaX) { pullGesture(e) }
        guard model.expanded, e.window === panel else { return e }
        if e.phase == .began { swipe = 0; swipeUsed = false; swipeSpeed = 0; swipePast = false }
        let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY
        if e.hasPreciseScrollingDeltas {
            // Fingers lifted (or the coast began): settle back, whatever the last event's direction. The final event
            // has no movement, so it must be handled before the sideways check or a short swipe leaves the page askew.
            // The page turns when you let go: far enough, or a quick flick the same way. Otherwise it springs back.
            if e.phase == .ended || e.phase == .cancelled || e.momentumPhase == .began {
                let step = swipe < 0 ? 1 : -1
                let flick = abs(swipeSpeed) > 7 && abs(swipe) > 18 && (swipeSpeed < 0) == (swipe < 0)
                if !swipeUsed, e.phase == .ended, abs(swipe) > 0, (abs(swipe) > Self.turnAt || flick), model.canPage(step) {
                    swipeUsed = true
                    model.page(step, travel: 90)
                } else if model.drag != 0 { withAnimation(Motion.settle) { model.drag = 0 } }
                let used = swipeUsed || swipe != 0
                swipe = 0
                return used || abs(dx) > abs(dy) ? nil : e
            }
            guard abs(dx) > abs(dy) else { return e }
            if e.momentumPhase != [] { return nil } // the coast after a swipe: already used
            swipe += dx
            swipeSpeed = dx
            let step = swipe < 0 ? 1 : -1
            // The page follows your fingers, easing off as it goes; past the first or last page it stretches and resists.
            model.drag = model.canPage(step) ? 80 * tanh(swipe / 140) : 26 * tanh(swipe / 120)
            // A light tick the moment letting go would turn the page, and again if you pull back below it.
            let past = abs(swipe) > Self.turnAt && model.canPage(step)
            if past != swipePast {
                swipePast = past
                if prefs.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            }
            return nil
        }
        // A mouse wheel: over the top bar, or with Shift (sideways), it turns pages, a notch at a time.
        let topBar = NSEvent.mouseLocation.y > openRect.maxY - 14 - model.topBar
        let step = abs(dx) > abs(dy) ? dx : (topBar ? dy : 0)
        guard step != 0 else { return e }
        if Date().timeIntervalSince(lastWheel) > 0.22 {
            lastWheel = Date()
            model.page(step < 0 ? 1 : -1, travel: 40)
        }
        return nil
    }

    /// Opens on a tab for a moment (a timer finishing), then closes unless the pointer is on it.
    private func peek(_ tab: Tab) {
        open(tab)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, !self.openRect.contains(NSEvent.mouseLocation), !self.panel.hasKeyboard, !self.askSession else { return }
            self.close()
        }
    }
}

/// A system-wide shortcut through Carbon: needs no Accessibility permission.
final class HotKey {
    private var ref: EventHotKeyRef?
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false
    private static var next: UInt32 = 1

    init(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        if !Self.installed {
            Self.installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                DispatchQueue.main.async { HotKey.actions[id.id]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let id = Self.next; Self.next += 1
        Self.actions[id] = action
        RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: OSType(0x444E4348), id: id), GetApplicationEventTarget(), 0, &ref)
    }
    deinit { if let ref { UnregisterEventHotKey(ref) } }
}
