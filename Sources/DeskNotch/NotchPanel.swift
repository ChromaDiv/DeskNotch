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
    private var hotKey: HotKey?
    private let prefs = Prefs.shared

    static let margin: CGFloat = 24 // room for the shadow around the open notch

    init() {
        let host = NSHostingView(rootView: NotchRoot(close: { [weak self] in self?.close() })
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
        hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey)) { [weak self] in self?.toggleAsk() }
        model.focus.onFinish = { [weak self] in self?.peek(.focus) }
        // Scripting: `notifyutil`-style posts open a tab or close, e.g. for Shortcuts or testing.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.mymaclab.desknotch.open"), object: nil, queue: .main) { [weak self] n in
            if let t = (n.object as? String).flatMap(Tab.init(rawValue:)) { self?.open(t) } else { self?.close() }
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
        let w = NotchModel.openWidth + Self.margin * 2 + 40
        let h = model.notch.height + Tab.allCases.map(\.bodyHeight).max()! + Self.margin * 2 + 10
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true)
    }

    // MARK: hit areas, in screen points

    private func rect(_ size: CGSize, pad: CGFloat) -> NSRect {
        guard let s = screen else { return .zero }
        let floatGap: CGFloat = prefs.style == .floating ? 6 : 0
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
                    let w = DispatchWorkItem { [weak self] in self?.open(self?.dragging == true ? .shelf : nil) }
                    openWork = w
                    DispatchQueue.main.asyncAfter(deadline: .now() + (dragging ? 0 : prefs.openDelay), execute: w)
                }
            } else { openWork?.cancel(); openWork = nil }
        } else {
            let keep = panel.isKeyWindow || model.ask.streaming || dragging
            if openRect.contains(p) || keep { closeWork?.cancel(); closeWork = nil }
            else if closeWork == nil {
                let w = DispatchWorkItem { [weak self] in self?.close() }
                closeWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: w)
            }
        }
    }

    func open(_ tab: Tab? = nil) {
        openWork = nil
        closeWork?.cancel(); closeWork = nil
        guard !model.expanded || tab != nil else { return }
        panel.ignoresMouseEvents = false
        if prefs.haptics && !model.expanded { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            if let tab { model.tab = tab }
            model.expanded = true
        }
    }

    func close() {
        closeWork = nil; openWork?.cancel(); openWork = nil
        guard model.expanded else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.92)) { model.expanded = false }
        panel.ignoresMouseEvents = true
        if panel.isKeyWindow { panel.orderOut(nil); panel.orderFrontRegardless() } // hand typing back to your app
    }

    func toggleAsk() {
        if model.expanded && model.tab == .ask && panel.isKeyWindow { close(); return }
        open(.ask)
        panel.makeKey()
        model.focusAsk += 1
    }

    func toggle() { model.expanded ? close() : open() }

    /// Opens on a tab for a moment (a timer finishing), then closes unless the pointer is on it.
    private func peek(_ tab: Tab) {
        open(tab)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, !self.openRect.contains(NSEvent.mouseLocation), !self.panel.isKeyWindow else { return }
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
