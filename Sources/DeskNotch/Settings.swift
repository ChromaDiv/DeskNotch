import SwiftUI
import ServiceManagement

final class SettingsTab: ObservableObject {
    @Published var selection = "appearance"
    /// Older names for pages, still used by links around the app.
    func open(_ id: String) {
        selection = ["general": "appearance", "weather": "today", "ai": "ask", "live": "alerts"][id] ?? id
    }
}

/// One category in the sidebar.
struct SettingsPane: Identifiable, Hashable {
    let id: String, title: String, icon: String, color: Color, subtitle: String
    static let all: [SettingsPane] = [
        .init(id: "appearance", title: "Appearance", icon: "paintpalette.fill", color: .purple, subtitle: "Shape, theme and colour of the notch."),
        .init(id: "pages", title: "Pages", icon: "square.grid.2x2.fill", color: .blue, subtitle: "What's inside the notch, and what the closed pill shows."),
        .init(id: "behaviour", title: "Behaviour", icon: "cursorarrow.motionlines", color: .gray, subtitle: "How the notch opens, and keys to reach it."),
        .init(id: "alerts", title: "Alerts", icon: "bell.badge.fill", color: .red, subtitle: "What pops up in the notch while you work."),
        .init(id: "today", title: "Today", icon: "sun.max.fill", color: .orange, subtitle: "Your city, calendar, prayer times and water."),
        .init(id: "tools", title: "Tools", icon: "timer", color: .teal, subtitle: "Focus timer and clipboard history."),
        .init(id: "ask", title: "Ask AI", icon: "sparkles", color: .indigo, subtitle: "Answers, sums and translation with your own key."),
        .init(id: "about", title: "About", icon: "info.circle.fill", color: .secondary, subtitle: "")
    ]
}

/// A rounded, coloured icon, like System Settings uses for its categories.
struct IconTile: View {
    var icon: String
    var color: Color
    var size: CGFloat = 20
    var body: some View {
        // Proportions as in System Settings: the symbol fills most of the tile.
        Image(systemName: icon)
            .font(.system(size: size * 0.6, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous).fill(color.gradient))
    }
}

struct SettingsView: View {
    @Environment(Prefs.self) private var prefs
    @ObservedObject var tab: SettingsTab

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.all, selection: Binding(get: { tab.selection }, set: { if let v = $0 { tab.selection = v } })) { p in
                HStack(spacing: 8) {
                    IconTile(icon: p.icon, color: p.color)
                    Text(p.title).font(.system(size: 13))
                }
                .padding(.vertical, 4)
                    .tag(p.id)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 220)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            let pane = SettingsPane.all.first { $0.id == tab.selection } ?? SettingsPane.all[0]
            Group {
                switch pane.id {
                case "pages": PagesSettings()
                case "behaviour": BehaviourSettings()
                case "alerts": LiveSettings()
                case "today": TodaySettings()
                case "tools": ToolsSettings()
                case "ask": AISettings()
                case "about": AboutView()
                default: GeneralSettings()
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { if pane.id != "about" { PaneHeader(pane: pane) } }
            .id(pane.id)
        }
        .frame(width: 780, height: 600)
    }
}

/// The big icon, title and one-line explanation at the top of each page.
struct PaneHeader: View {
    var pane: SettingsPane
    var body: some View {
        HStack(spacing: 14) {
            IconTile(icon: pane.icon, color: pane.color, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(pane.title).font(.title2.weight(.bold))
                Text(pane.subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 4)
        .background(.background)
    }
}

/// A toggle row with a small coloured icon, for lists of on/off features.
struct FeatureToggle: View {
    var title: String
    var detail: String? = nil
    var icon: String
    var color: Color
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 10) {
                IconTile(icon: icon, color: color, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }
}

struct GeneralSettings: View {
    @Environment(Prefs.self) private var prefs
    /// The rest of the themes; open from the start if one of them is the current theme.
    @Local private var moreThemes = !Theme.main.contains(Prefs.shared.theme)

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                Picker("Shape", selection: $prefs.shape) { ForEach(NotchShape.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                Picker("Pill width", selection: $prefs.width) {
                    Text("Small").tag(NotchWidth.compact); Text("Medium").tag(NotchWidth.medium); Text("Large").tag(NotchWidth.large)
                }
                .pickerStyle(.segmented)
                .disabled(AppDelegate.shared.controller.model.hasNotch && prefs.shape == .notch)
            } header: { Text("Notch") } footer: {
                Text(AppDelegate.shared.controller.model.hasNotch ? (prefs.shape == .notch ? "Notch wraps your MacBook's camera exactly." : "Pill floats just below your MacBook's camera.")
                     : "Notch grows from the top edge; Pill floats just below it. Small is an iPhone 18 Pro Max's Dynamic Island.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    ForEach(moreThemes ? Theme.allCases : Theme.main) { t in
                        ThemeCard(theme: t, shape: prefs.shape, selected: prefs.theme == t) { withAnimation(.spring(response: 0.35)) { prefs.theme = t } }
                    }
                }
                .padding(.vertical, 6)
                Button { withAnimation(.snappy) { moreThemes.toggle() } } label: {
                    Label(moreThemes ? "Show fewer themes" : "Show 6 more themes", systemImage: moreThemes ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.link)
                .frame(maxWidth: .infinity)
            } header: { Text("Theme") }
            Section {
                LabeledContent("Accent colour") {
                    HStack(spacing: 10) {
                        ForEach(Accent.allCases) { a in
                            Button { withAnimation(.snappy) { prefs.accent = a } } label: {
                                Group {
                                    if a == .artwork {
                                        Circle().fill(AngularGradient(colors: [.pink, .orange, .yellow, .green, .blue, .purple, .pink], center: .center))
                                    } else { Circle().fill(a.fixed) }
                                }
                                .frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(.white, lineWidth: prefs.accent == a ? 2.5 : 0))
                                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                                .scaleEffect(prefs.accent == a ? 1.12 : 1)
                            }
                            .buttonStyle(.plain).help(a.title)
                        }
                    }
                }
            } footer: {
                Text("Used for buttons, progress and highlights. The rainbow one takes the colour of the album art.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct PagesSettings: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                ForEach(Tab.allCases) { t in
                    let on = !prefs.hiddenTabs.contains(t.rawValue)
                    FeatureToggle(title: t.title, icon: t.icon, color: t.color, isOn: Binding(get: { on }, set: { v in
                        if v { prefs.hiddenTabs.removeAll { $0 == t.rawValue } } else { prefs.hiddenTabs.append(t.rawValue) }
                    }))
                    // Keep at least one page.
                    .disabled(on && Tab.allCases.count - prefs.hiddenTabs.count <= 1)
                }
            } header: { Text("Pages in the notch") } footer: {
                Text("Pages you switch off are skipped when you swipe. Their keyboard shortcuts still open them.").foregroundStyle(.secondary)
            }
            Section {
                Picker("Left side", selection: $prefs.leftWidget) { ForEach(Widget.allCases) { Text($0.title).tag($0) } }
                Picker("Right side", selection: $prefs.rightWidget) { ForEach(Widget.allCases) { Text($0.title).tag($0) } }
            } header: { Text("Closed notch") } footer: {
                Text("Shown beside the pill while nothing is playing and no timer is running.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct BehaviourSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section("Opening") {
                LabeledContent("Open after") {
                    HStack {
                        Slider(value: $prefs.openDelay, in: 0...0.4, step: 0.02).frame(width: 180)
                        Text(prefs.openDelay < 0.01 ? "Instantly" : "\(Int(prefs.openDelay * 1000)) ms").monospacedDigit().frame(width: 70, alignment: .leading)
                    }
                }
                Toggle("Tap on the trackpad when it opens", isOn: $prefs.haptics)
                Toggle("Show lyrics on the Music page", isOn: $prefs.showLyrics)
                Toggle("Open DeskNotch when you log in", isOn: $login)
                    .onChange(of: login) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { login = SMAppService.mainApp.status == .enabled }
                    }
            }
            Section("Keyboard and trackpad") {
                LabeledContent("Ask from anywhere") { KeyCaps(keys: ["⌃", "⌥", "Space"]) }
                LabeledContent("Copy text from the screen") { KeyCaps(keys: ["⌃", "⌥", "O"]) }
                LabeledContent("Next or previous page") { KeyCaps(keys: ["⌘", "←", "→"]) }
                LabeledContent("Jump to a page") { KeyCaps(keys: ["⌘", "1–9"]) }
                LabeledContent("Turn pages", value: "Swipe sideways with two fingers")
                LabeledContent("Open or close", value: "Swipe down on the pill, up to close")
            }
        }
        .formStyle(.grouped)
    }
}

/// A label on the left; the number and its − + buttons on the right.
struct NumberRow: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step = 1
    var unit: String
    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text("\(value) \(unit)").monospacedDigit().foregroundStyle(.secondary)
                Stepper("", value: $value, in: range, step: step).labelsHidden()
            }
        }
    }
}

/// Keys drawn as little keycaps.
struct KeyCaps: View {
    var keys: [String]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { k in
                Text(k).font(.system(size: 11.5, weight: .medium).monospaced())
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.quaternary))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
            }
        }
    }
}

struct ToolsSettings: View {
    @Environment(Prefs.self) private var prefs
    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                NumberRow(title: "Focus", value: $prefs.focusMinutes, range: 5...90, step: 5, unit: "min")
                NumberRow(title: "Break", value: $prefs.breakMinutes, range: 1...30, unit: "min")
            } header: { Text("Focus timer") } footer: {
                Text("Four focus rounds make a set. The pill counts down while a round runs.").foregroundStyle(.secondary)
            }
            Section {
                Picker("Keep", selection: $prefs.clipLimit) {
                    ForEach([50, 100, 200, 500], id: \.self) { Text("Last \($0) items").tag($0) }
                }
            } header: { Text("Clipboard history") } footer: {
                Text("Passwords copied from password managers are never kept. History stays on this Mac.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ThemeCard: View {
    var theme: Theme
    var shape: NotchShape
    var selected: Bool
    var pick: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 8) {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.36, green: 0.42, blue: 0.62), Color(red: 0.78, green: 0.5, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    let floats = shape == .pill
                    // Previews can draw past their edges (drifting light); they must never take a neighbour's click.
                    ThemeFill(theme: theme, outline: NotchOutline(flare: floats ? 0 : 5, radius: floats ? 14 : 12, floating: floats), raised: false, accent: .accentColor)
                        .allowsHitTesting(false)
                        .overlay {
                            HStack(spacing: 5) {
                                Capsule().frame(width: 26, height: 4)
                                Capsule().frame(width: 14, height: 4).opacity(0.5)
                            }
                            .foregroundStyle(theme.isLight ? Color.black.opacity(0.6) : Color.white.opacity(0.8))
                        }
                        .frame(width: floats ? 96 : 104, height: floats ? 32 : 38)
                        .padding(.top, floats ? 6 : 0)
                }
                .frame(width: 140, height: 64)
                .overlay(alignment: .bottomTrailing) {
                    if theme == .glassDark {
                        Label("Creator's favourite", systemImage: "heart.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2.5)
                            .background(Capsule().fill(.pink.gradient))
                            .padding(5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5))
                Text(theme.title).font(.callout.weight(selected ? .semibold : .regular))
            }
            .contentShape(Rectangle())
            .scaleEffect(hover ? 1.03 : 1)
            .animation(.spring(response: 0.25), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(theme.detail)
    }
}

struct AISettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var claudeKey = ""
    @Local private var geminiKey = ""
    @Local private var hasClaude = Keychain.get("claude") != nil
    @Local private var hasGemini = Keychain.get("gemini") != nil
    private let languages = ["English", "Urdu", "Arabic", "Hindi", "Spanish", "French", "German", "Turkish", "Indonesian", "Chinese", "Japanese", "Korean", "Portuguese", "Russian", "Italian"]

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                Picker("Answer with", selection: $prefs.provider) { ForEach(Provider.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                Picker("Translate into", selection: $prefs.translateTo) { ForEach(languages, id: \.self) { Text($0) } }
            } footer: {
                Text("Your key stays in your Mac's keychain and goes only to the company you pick. You pay them directly; DeskNotch adds nothing.")
                    .foregroundStyle(.secondary)
            }
            Section {
                keyField("Claude API key", text: $claudeKey, saved: $hasClaude, account: "claude")
                TextField("Model", text: $prefs.claudeModel)
                Link("Get a Claude key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
            } header: { keyHeader("Claude", saved: hasClaude) }
            Section {
                keyField("Gemini API key", text: $geminiKey, saved: $hasGemini, account: "gemini")
                TextField("Model", text: $prefs.geminiModel)
                Link("Get a free Gemini key at aistudio.google.com", destination: URL(string: "https://aistudio.google.com/apikey")!)
            } header: { keyHeader("Gemini", saved: hasGemini) }
        }
        .formStyle(.grouped)
    }

    private func keyHeader(_ name: String, saved: Bool) -> some View {
        HStack {
            Text(name)
            Spacer()
            Label(saved ? "Key saved" : "No key yet", systemImage: saved ? "checkmark.circle.fill" : "circle.dashed")
                .font(.caption).foregroundStyle(saved ? .green : .secondary)
        }
    }

    private func keyField(_ title: String, text: Binding<String>, saved: Binding<Bool>, account: String) -> some View {
        HStack {
            SecureField(title, text: text, prompt: Text(saved.wrappedValue ? "Saved. Paste a new key to replace it" : "Paste your key"))
                .onSubmit { save(text, saved, account) }
            Button(saved.wrappedValue && text.wrappedValue.isEmpty ? "Remove" : "Save") {
                if text.wrappedValue.isEmpty { Keychain.set("", for: account); saved.wrappedValue = false } else { save(text, saved, account) }
            }
            .disabled(!saved.wrappedValue && text.wrappedValue.isEmpty)
        }
    }

    private func save(_ text: Binding<String>, _ saved: Binding<Bool>, _ account: String) {
        guard !text.wrappedValue.isEmpty else { return }
        Keychain.set(text.wrappedValue, for: account)
        text.wrappedValue = ""
        saved.wrappedValue = true
    }
}

struct CitySection: View {
    @Environment(Prefs.self) private var prefs
    @Local private var query = ""
    @Local private var results: [WeatherService.Place] = []
    @Local private var searching = false
    @Local private var searched = ""
    @Local private var task: Task<Void, Never>?

    var body: some View {
            Section {
                LabeledContent("City", value: prefs.city.isEmpty ? "Not set" : prefs.city)
                // A visible search box that searches as you type: a bare form field had no outline, so it was hard to find.
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search for a city", text: $query, prompt: Text("Type a city, like Lahore"))
                        .textFieldStyle(.plain).labelsHidden()
                        .onSubmit { search(now: true) }
                        .onChange(of: query) { _, _ in search(now: false) }
                    if searching { ProgressView().controlSize(.small) }
                    else if !query.isEmpty {
                        Button { query = ""; results = []; searched = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).help("Clear")
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                if results.isEmpty, !searching, !searched.isEmpty, searched == query.trimmingCharacters(in: .whitespaces) {
                    Text("No city called \u{201C}\(searched)\u{201D}. Check the spelling, or try a nearby bigger city.").foregroundStyle(.secondary)
                }
                ForEach(results) { p in CityRow(place: p) { choose(p) } }
            } header: { Text("Your city") } footer: {
                Text("For weather and prayer times. No location access: only the city you choose is used. Weather by Open-Meteo.com.")
                    .foregroundStyle(.secondary)
            }
    }

    private func choose(_ p: WeatherService.Place) {
        prefs.city = p.name; prefs.lat = p.lat; prefs.lon = p.lon
        results = []; query = ""; searched = ""
        AppDelegate.shared.controller.model.weather.refresh()
        AppDelegate.shared.controller.model.prayer.refresh()
    }

    /// Searches shortly after you stop typing (or at once on Return); only the latest search's results are shown.
    private func search(now: Bool) {
        task?.cancel()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { results = []; searched = ""; searching = false; return }
        task = Task {
            if !now { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            await MainActor.run { searching = true }
            let r = await WeatherService.search(q)
            guard !Task.isCancelled else { return }
            await MainActor.run { results = r; searched = q; searching = false }
        }
    }
}

/// One search result: lights up under the pointer, and the whole row picks the city.
struct CityRow: View {
    var place: WeatherService.Place
    var pick: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 6) {
                Image(systemName: "mappin.circle.fill").foregroundStyle(hover ? Color.accentColor : .secondary)
                Text(place.name).bold()
                Text(place.region).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Text("Use").font(.callout.weight(.medium)).foregroundStyle(Color.accentColor).opacity(hover ? 1 : 0)
            }
            .padding(.vertical, 2).padding(.horizontal, 4)
            .background(hover ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct LiveSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var trusted = AXIsProcessTrusted()

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                FeatureToggle(title: "Meetings", detail: "Count down to the next one, with a Join button", icon: "video.fill", color: .green, isOn: $prefs.meetingPill)
                Picker(selection: $prefs.eventAlert) {
                    Text("Never").tag(0)
                    ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min before").tag($0) }
                } label: {
                    HStack(spacing: 10) { IconTile(icon: "calendar", color: .red, size: 24); Text("Upcoming events") }
                }
            } header: { Text("Your day") }
            Section {
                FeatureToggle(title: "Downloads", detail: "Progress in the pill, then onto the Shelf", icon: "arrow.down.circle.fill", color: .blue, isOn: $prefs.downloads)
                FeatureToggle(title: "Screenshots", detail: "New ones go straight onto the Shelf", icon: "camera.viewfinder", color: .gray, isOn: $prefs.screenshots)
            } header: { Text("Files") }
            Section {
                FeatureToggle(title: "Battery", detail: "When you plug in or unplug", icon: "battery.100percent.bolt", color: .green, isOn: $prefs.chargingAlert)
                FeatureToggle(title: "Caps Lock", detail: "When it turns on or off", icon: "capslock.fill", color: .orange, isOn: $prefs.capsLockAlert)
                FeatureToggle(title: "Keyboard language", detail: "Which one you switched to", icon: "keyboard.fill", color: .teal, isOn: $prefs.inputSourceAlert)
                FeatureToggle(title: "Bluetooth", detail: "AirPods and other devices connecting", icon: "airpods", color: .blue, isOn: $prefs.bluetoothAlert)
                FeatureToggle(title: "Camera and microphone", detail: "A small dot while an app is using them", icon: "mic.fill", color: .orange, isOn: $prefs.privacyDots)
            } header: { Text("Your Mac") }
            Section {
                FeatureToggle(title: "Volume and brightness", detail: "Show the level in the notch", icon: "speaker.wave.2.fill", color: .pink, isOn: $prefs.levelHUD)
                Toggle("Hide the Mac's own volume and brightness box", isOn: $prefs.replaceHUD)
                    .disabled(!prefs.levelHUD)
                if prefs.replaceHUD && !trusted {
                    HStack {
                        Label("Needs Accessibility so DeskNotch can handle those keys.", systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.orange)
                        Spacer()
                        Button("Allow…") {
                            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
                        }
                    }
                }
                Toggle("Click when the volume changes", isOn: $prefs.volumeClick).disabled(!prefs.replaceHUD)
            } header: { Text("Volume and brightness") } footer: {
                Text("Hold ⌥⇧ while pressing a key for finer steps.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: prefs.replaceHUD) { AppDelegate.shared.controller.applyLive() }
        .onChange(of: prefs.downloads) { AppDelegate.shared.controller.applyLive() }
        .onChange(of: prefs.screenshots) { AppDelegate.shared.controller.applyLive() }
        .onChange(of: prefs.bluetoothAlert) { AppDelegate.shared.controller.applyLive() }
        // Accessibility is granted in System Settings; notice when it is.
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            let t = AXIsProcessTrusted()
            if t != trusted { trusted = t; AppDelegate.shared.controller.applyLive() }
        }
    }
}

struct AccessButton: View {
    var allowed: Bool
    var ask: () -> Void
    var body: some View {
        if allowed { Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
        else { Button("Connect…", action: ask) }
    }
}

struct TodaySettings: View {
    @Environment(Prefs.self) private var prefs
    private let methods: [(Int, String)] = [(1, "University of Islamic Sciences, Karachi"), (2, "Islamic Society of North America"), (3, "Muslim World League"),
                                            (4, "Umm al-Qura, Makkah"), (5, "Egyptian General Authority"), (8, "Gulf Region"), (9, "Kuwait"), (10, "Qatar"),
                                            (11, "Majlis Ugama Islam Singapura"), (12, "Union des Organisations Islamiques de France"), (13, "Diyanet, Turkey"),
                                            (15, "Moonsighting Committee Worldwide")]

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            CitySection()
            Section {
                LabeledContent("Calendar") { AccessButton(allowed: AppDelegate.shared.controller.model.calendar.allowed) { AppDelegate.shared.controller.model.calendar.request() } }
                LabeledContent("Reminders") { AccessButton(allowed: AppDelegate.shared.controller.model.reminders.allowed) { AppDelegate.shared.controller.model.reminders.requestAccess() } }
            } header: { Text("Calendar and reminders") } footer: {
                Text("Your next events show on Today; reminders sit with your to-dos on Focus. Nothing leaves your Mac.").foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show prayer times", isOn: $prefs.prayers)
                Picker("Calculation", selection: $prefs.prayerMethod) { ForEach(methods, id: \.0) { Text($0.1).tag($0.0) } }
                Picker("Asr", selection: $prefs.hanafiAsr) { Text("Hanafi (later)").tag(true); Text("Shafi'i, Maliki, Hanbali").tag(false) }
                Toggle("Alert in the notch at each prayer", isOn: $prefs.prayerAlerts)
            } header: { Text("Prayer times") } footer: {
                Text(prefs.city.isEmpty ? "Set your city above first." : "For \(prefs.city), from AlAdhan.com.").foregroundStyle(.secondary)
            }
            .onChange(of: prefs.prayers) { refresh() }
            .onChange(of: prefs.prayerMethod) { refresh() }
            .onChange(of: prefs.hanafiAsr) { refresh() }
            .onChange(of: prefs.prayerAlerts) { refresh() }
            Section {
                NumberRow(title: "Daily goal", value: $prefs.waterGoal, range: 1...20, unit: "glasses")
                Picker("Remind me", selection: $prefs.waterEvery) {
                    Text("Never").tag(0)
                    ForEach([30, 45, 60, 90, 120], id: \.self) { Text("Every \($0) minutes").tag($0) }
                }
            } header: { Text("Water") } footer: {
                Text("Reminders come between 8 am and 10 pm, and stop once you reach your goal.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func refresh() { AppDelegate.shared.controller.model.prayer.refresh() }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 110, height: 110)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
            Text("DeskNotch").font(.system(size: 30, weight: .bold))
            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")").foregroundStyle(.secondary)
            Text("Free and open source, from MyMacLab.\nNo account, no ads, no tracking.").multilineTextAlignment(.center).padding(.top, 4)
            HStack(spacing: 10) {
                Link(destination: URL(string: "https://mymaclab.com")!) { Label("mymaclab.com", systemImage: "globe") }
                    .buttonStyle(.bordered)
                Link(destination: URL(string: "https://github.com/ChromaDiv/DeskNotch")!) { Label("Source on GitHub", systemImage: "chevron.left.forwardslash.chevron.right") }
                    .buttonStyle(.bordered)
            }
            .padding(.top, 6)
            Spacer()
            Text("Lyrics from LRCLIB · Weather by Open-Meteo · Prayer times from AlAdhan · Rates by ExchangeRate-API")
                .font(.caption).foregroundStyle(.secondary).padding(.bottom, 20)
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
