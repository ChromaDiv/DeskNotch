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
            WeatherSettings().tabItem { Label("Weather", systemImage: "cloud.sun") }.tag("weather")
            AboutView().tabItem { Label("About", systemImage: "info.circle") }.tag("about")
        }
        .frame(width: 560, height: 470)
    }
}

struct GeneralSettings: View {
    @Environment(Prefs.self) private var prefs
    @Local private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section("Look") {
                HStack(spacing: 12) {
                    ForEach(NotchStyle.allCases) { s in StyleCard(style: s, selected: prefs.style == s) { withAnimation(.spring(response: 0.35)) { prefs.style = s } } }
                }
                .padding(.vertical, 4)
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
                LabeledContent("Ask from anywhere", value: "⌃⌥Space")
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

struct StyleCard: View {
    var style: NotchStyle
    var selected: Bool
    var pick: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 8) {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.36, green: 0.42, blue: 0.62), Color(red: 0.78, green: 0.5, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    preview.padding(.top, style == .floating ? 5 : 0)
                }
                .frame(width: 140, height: 70)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5))
                Text(style.title).font(.callout.weight(selected ? .semibold : .regular))
            }
            .scaleEffect(hover ? 1.03 : 1)
            .animation(.spring(response: 0.25), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(style.detail)
    }

    @ViewBuilder private var preview: some View {
        let shape = NotchOutline(flare: style == .floating ? 0 : 5, radius: style == .floating ? 12 : 12, floating: style == .floating)
        switch style {
        case .classic: shape.fill(.black).frame(width: 100, height: 40)
        case .glass: shape.fill(.ultraThinMaterial).overlay(shape.fill(.black.opacity(0.25))).frame(width: 100, height: 40)
        case .floating: shape.fill(.black.opacity(0.92)).frame(width: 96, height: 36).shadow(radius: 4, y: 2)
        }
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
            Text("Lyrics from LRCLIB · Weather by Open-Meteo · Rates by ExchangeRate-API").font(.caption).foregroundStyle(.secondary)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
