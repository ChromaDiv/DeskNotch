import SwiftUI
import ServiceManagement

final class SettingsTab: ObservableObject { @Published var selection = "general" }

struct SettingsView: View {
    @Environment(Prefs.self) private var prefs
    @ObservedObject var tab: SettingsTab

    var body: some View {
        TabView(selection: $tab.selection) {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            AISettings().tabItem { Label("Ask", systemImage: "sparkles") }.tag("ai")
            WeatherSettings().tabItem { Label("City", systemImage: "cloud.sun") }.tag("weather")
            TodaySettings().tabItem { Label("Today", systemImage: "sun.horizon") }.tag("today")
            LiveSettings().tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }.tag("live")
            AboutView().tabItem { Label("About", systemImage: "info.circle") }.tag("about")
        }
        .frame(width: 580, height: 790)
    }
}

struct GeneralSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var login = SMAppService.mainApp.status == .enabled
    /// The rest of the themes; open from the start if one of them is the current theme.
    @Local private var moreThemes = !Theme.main.contains(Prefs.shared.theme)

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section("Look") {
                Picker("Shape", selection: $prefs.shape) { ForEach(NotchShape.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(moreThemes ? Theme.allCases : Theme.main) { t in
                        ThemeCard(theme: t, shape: prefs.shape, selected: prefs.theme == t) { withAnimation(.spring(response: 0.35)) { prefs.theme = t } }
                    }
                }
                .padding(.vertical, 4)
                Button(moreThemes ? "Show fewer" : "Show more") { withAnimation(.snappy) { moreThemes.toggle() } }
                    .buttonStyle(.link)
                    .frame(maxWidth: .infinity)
                Picker("Pill width", selection: $prefs.width) {
                    Text("Small").tag(NotchWidth.compact); Text("Medium").tag(NotchWidth.medium); Text("Large").tag(NotchWidth.large)
                }
                    .pickerStyle(.segmented)
                    .help("Small is the size of iPhone 18 Pro Max's Dynamic Island, Medium the iPhone 17 Pro Max's, Large wider. On a MacBook's notch it matches the notch.")
                LabeledContent("Accent") {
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
            }
            Section {
                ForEach(Tab.allCases) { t in
                    let on = !prefs.hiddenTabs.contains(t.rawValue)
                    Toggle(isOn: Binding(get: { on }, set: { v in
                        if v { prefs.hiddenTabs.removeAll { $0 == t.rawValue } } else { prefs.hiddenTabs.append(t.rawValue) }
                    })) { Label(t.title, systemImage: t.icon) }
                    // Keep at least one page.
                    .disabled(on && Tab.allCases.count - prefs.hiddenTabs.count <= 1)
                }
            } header: { Text("Pages") } footer: {
                Text("Switched-off pages leave the tab bar. Their shortcuts still work.").foregroundStyle(.secondary)
            }
            Section {
                Picker("Left of the camera", selection: $prefs.leftWidget) { ForEach(Widget.allCases) { Text($0.title).tag($0) } }
                Picker("Right of the camera", selection: $prefs.rightWidget) { ForEach(Widget.allCases) { Text($0.title).tag($0) } }
            } header: { Text("Closed notch") } footer: {
                Text("Shown while nothing is playing and no timer is running.").foregroundStyle(.secondary)
            }
            Section("Behaviour") {
                LabeledContent("Open after") {
                    HStack {
                        Slider(value: $prefs.openDelay, in: 0...0.4, step: 0.02).frame(width: 180)
                        Text(prefs.openDelay < 0.01 ? "Instantly" : "\(Int(prefs.openDelay * 1000)) ms").monospacedDigit().frame(width: 70, alignment: .leading)
                    }
                }
                Toggle("Tap of feedback on the trackpad when it opens", isOn: $prefs.haptics)
                Toggle("Show lyrics under the song", isOn: $prefs.showLyrics)
                Toggle("Open DeskNotch when you log in", isOn: $login)
                    .onChange(of: login) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { login = SMAppService.mainApp.status == .enabled }
                    }
                Picker("Mention events", selection: $prefs.eventAlert) {
                    Text("Never").tag(0)
                    ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) minutes before").tag($0) }
                }
                Toggle("Show the battery when you plug in or unplug", isOn: $prefs.chargingAlert)
                LabeledContent("Ask from anywhere", value: "⌃⌥Space")
                LabeledContent("Copy text from the screen", value: "⌃⌥O")
                LabeledContent("Turn pages", value: "Swipe sideways, or ⌘← ⌘→, ⌘1–6")
            }
            Section("Clipboard") {
                Picker("Keep", selection: $prefs.clipLimit) {
                    ForEach([50, 100, 200, 500], id: \.self) { Text("Last \($0) items").tag($0) }
                }
                Text("Passwords copied from password managers are never kept. History stays on this Mac.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Focus timer") {
                Stepper("Focus: \(prefs.focusMinutes) min", value: $prefs.focusMinutes, in: 5...90, step: 5)
                Stepper("Break: \(prefs.breakMinutes) min", value: $prefs.breakMinutes, in: 1...30)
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
            Section("Claude") {
                keyField("Claude API key", text: $claudeKey, saved: $hasClaude, account: "claude")
                TextField("Model", text: $prefs.claudeModel)
                Link("Get a Claude key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
            }
            Section("Gemini") {
                keyField("Gemini API key", text: $geminiKey, saved: $hasGemini, account: "gemini")
                TextField("Model", text: $prefs.geminiModel)
                Link("Get a free Gemini key at aistudio.google.com", destination: URL(string: "https://aistudio.google.com/apikey")!)
            }
        }
        .formStyle(.grouped)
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

struct WeatherSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var query = ""
    @Local private var results: [WeatherService.Place] = []
    @Local private var searching = false

    var body: some View {
        Form {
            Section {
                LabeledContent("City", value: prefs.city.isEmpty ? "Not set" : prefs.city)
                HStack {
                    TextField("Search for a city", text: $query).onSubmit(search)
                    Button("Search", action: search).disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if searching { ProgressView().controlSize(.small) }
                ForEach(results) { p in
                    Button {
                        prefs.city = p.name; prefs.lat = p.lat; prefs.lon = p.lon
                        results = []; query = ""
                        AppDelegate.shared.controller.model.weather.refresh()
                        AppDelegate.shared.controller.model.prayer.refresh()
                    } label: {
                        HStack { Text(p.name).bold(); Text(p.region).foregroundStyle(.secondary); Spacer() }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("Weather data by Open-Meteo.com (CC BY 4.0). No account, no location access: only the city you choose is used.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true
        Task { let r = await WeatherService.search(q); await MainActor.run { results = r; searching = false } }
    }
}

struct LiveSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var trusted = AXIsProcessTrusted()

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                Toggle("Show volume and brightness in the notch", isOn: $prefs.levelHUD)
                Toggle("Hide the Mac's own volume and brightness box", isOn: $prefs.replaceHUD)
                    .disabled(!prefs.levelHUD)
                if prefs.replaceHUD && !trusted {
                    HStack {
                        Text("Needs Accessibility, so DeskNotch can handle the volume and brightness keys.").font(.callout).foregroundStyle(.secondary)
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
            Section("Calendar and Reminders") {
                LabeledContent("Next event on Home") { AccessButton(allowed: AppDelegate.shared.controller.model.calendar.allowed) { AppDelegate.shared.controller.model.calendar.request() } }
                LabeledContent("Reminders on Focus") { AccessButton(allowed: AppDelegate.shared.controller.model.reminders.allowed) { AppDelegate.shared.controller.model.reminders.requestAccess() } }
            }
            Section("Live in the notch") {
                Toggle("Downloads, with progress, then onto the Shelf", isOn: $prefs.downloads)
                Toggle("New screenshots onto the Shelf", isOn: $prefs.screenshots)
                Toggle("Count down to meetings, with a Join button", isOn: $prefs.meetingPill)
                Toggle("Dots while an app uses the camera or microphone", isOn: $prefs.privacyDots)
                Toggle("Caps Lock on and off", isOn: $prefs.capsLockAlert)
                Toggle("AirPods and other Bluetooth devices connecting", isOn: $prefs.bluetoothAlert)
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
        if allowed { Label("On", systemImage: "checkmark").foregroundStyle(.secondary) }
        else { Button("Allow…", action: ask) }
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
            Section {
                Toggle("Show prayer times", isOn: $prefs.prayers)
                Picker("Calculation", selection: $prefs.prayerMethod) { ForEach(methods, id: \.0) { Text($0.1).tag($0.0) } }
                Picker("Asr", selection: $prefs.hanafiAsr) { Text("Hanafi (later)").tag(true); Text("Shafi'i, Maliki, Hanbali").tag(false) }
                Toggle("Alert in the notch at each prayer", isOn: $prefs.prayerAlerts)
            } header: { Text("Prayer times") } footer: {
                Text(prefs.city.isEmpty ? "Set your city on the City tab first." : "For \(prefs.city), from AlAdhan.com.").foregroundStyle(.secondary)
            }
            .onChange(of: prefs.prayers) { refresh() }
            .onChange(of: prefs.prayerMethod) { refresh() }
            .onChange(of: prefs.hanafiAsr) { refresh() }
            .onChange(of: prefs.prayerAlerts) { refresh() }
            Section("Water") {
                Stepper("Goal: \(prefs.waterGoal) glasses a day", value: $prefs.waterGoal, in: 1...20)
                Picker("Remind me", selection: $prefs.waterEvery) {
                    Text("Never").tag(0)
                    ForEach([30, 45, 60, 90, 120], id: \.self) { Text("Every \($0) minutes").tag($0) }
                }
                Text("Reminders come between 8 am and 10 pm, and stop once you reach your goal.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func refresh() { AppDelegate.shared.controller.model.prayer.refresh() }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("DeskNotch").font(.title.bold())
            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")").foregroundStyle(.secondary)
            Text("Free and open source, from MyMacLab. No account, no ads, no tracking.").multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Link("mymaclab.com", destination: URL(string: "https://mymaclab.com")!)
                Link("Source on GitHub", destination: URL(string: "https://github.com/ChromaDiv/DeskNotch")!)
            }
            Spacer().frame(height: 8)
            Text("Lyrics from LRCLIB · Weather by Open-Meteo · Prayer times from AlAdhan · Rates by ExchangeRate-API").font(.caption).foregroundStyle(.secondary)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
