import AppKit
import SwiftUI

if CommandLine.arguments.contains("--selftest") {
    selfTest()
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static private(set) var shared: AppDelegate!
    private(set) var controller: NotchController!
    private var status: NSStatusItem!
    private var settings: NSWindow?
    private let settingsTab = SettingsTab()

    override init() { super.init(); Self.shared = self }

    func applicationDidFinishLaunching(_ n: Notification) {
        controller = NotchController()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "capsule.portrait.tophalf.filled", accessibilityDescription: "DeskNotch")
            ?? NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "DeskNotch")
        let menu = NSMenu()
        menu.addItem(withTitle: "Open the Notch", action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Ask…  ⌃⌥Space", action: #selector(ask), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Copy Text from Screen  ⌃⌥O", action: #selector(grab), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit DeskNotch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
    }

    @objc private func toggle() { controller.toggle() }
    @objc private func ask() { controller.toggleAsk() }
    @objc private func grab() { controller.grabText() }
    @objc private func openSettings() { showSettings() }

    func showSettings(tab: String = "appearance") {
        controller.close()
        settingsTab.open(tab)
        if settings == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 600), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "DeskNotch Settings"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden // each page has its own big title
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView(tab: settingsTab).environment(Prefs.shared))
            w.center()
            w.delegate = self
            settings = w
        }
        // A menu-bar-only app may put windows over another app's full-screen space. While Settings is open, act
        // like a normal app (Dock icon), so it opens on the desktop like any other window.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ n: Notification) {
        guard (n.object as? NSWindow) === settings else { return }
        NSApp.setActivationPolicy(.accessory) // back to the menu bar only
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
