import SwiftUI
import Security

/// Whether the notch grows out of the top edge (like the camera housing) or floats under it as a pill.
enum NotchShape: String, CaseIterable, Identifiable {
    case notch, pill
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// What the notch is made of.
enum Theme: String, CaseIterable, Identifiable {
    case black, pearl, glassDark, glassLight, frostedDark, twilight, gold, titanium, nebula, vinyl, ember, lagoon
    var id: String { rawValue }
    var title: String {
        ["black": "Black", "gold": "Gold", "titanium": "Titanium", "vinyl": "Vinyl", "ember": "Ember", "lagoon": "Lagoon", "frostedDark": "Frosted Dark",
         "glassDark": "Glass Dark", "glassLight": "Glass Light", "twilight": "Twilight", "nebula": "Nebula", "pearl": "Pearl"][rawValue]!
    }
    var detail: String {
        switch self {
        case .black: "Solid black; on a MacBook it blends into the camera notch."
        case .gold: "Pure black with a polished gold rim; a shimmer sweeps across it now and then."
        case .titanium: "Brushed graphite titanium with a metal rim and a soft highlight drifting across."
        case .frostedDark: "Thick frosted blur with a hint of your accent colour, Android-style."
        case .glassDark: "Polished Liquid Glass, tinted dark, as in macOS."
        case .glassLight: "Polished Liquid Glass, clear and light, as in macOS."
        case .twilight: "Black, with a soft glow of your accent colour near the top-left that slowly grows and fades."
        case .nebula: "A deep-space colour field that slowly drifts behind everything."
        case .pearl: "Light, with an iridescent sheen that shifts like mother-of-pearl."
        case .vinyl: "A black record: fine grooves behind the artwork, with a sheen that turns while music plays."
        case .ember: "Charcoal with a heat glow rising from below, breathing like live coals."
        case .lagoon: "Teal water glass with sunlight rippling across it."
        }
    }
    var isLight: Bool { self == .glassLight || self == .pearl }
    /// The first six, shown before "Show more" in Settings.
    static let main: [Theme] = [.black, .pearl, .glassDark, .glassLight, .frostedDark, .twilight]
}

/// The shape and theme together, for the views that need both.
struct Look: Equatable {
    var shape: NotchShape
    var theme: Theme
    var floats: Bool { shape == .pill }
    var isLight: Bool { theme.isLight }
}

enum Accent: String, CaseIterable, Identifiable {
    case sky, jade, amber, iris, rose, artwork
    var id: String { rawValue }
    var title: String { rawValue == "artwork" ? "From artwork" : rawValue.capitalized }
    var fixed: Color {
        switch self {
        case .jade: Color(red: 0.09, green: 0.79, blue: 0.55)
        case .amber: Color(red: 1, green: 0.71, blue: 0.28)
        case .iris: Color(red: 0.62, green: 0.55, blue: 1)
        case .rose: Color(red: 1, green: 0.42, blue: 0.55)
        case .sky, .artwork: Color(red: 0.35, green: 0.72, blue: 1)
        }
    }
}

/// How wide the closed pill is on screens without a camera notch: the iPhone 18 Pro Max's Dynamic Island
/// (13.5 mm, about 82 pt), the iPhone 17 Pro Max's (20.8 mm, about 126 pt), or wider.
enum NotchWidth: String, CaseIterable, Identifiable {
    case compact, medium, large
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var points: CGFloat { switch self { case .compact: 82; case .medium: 126; case .large: 160 } }
}

/// What the closed notch shows on either side of the camera when nothing is playing.
enum Widget: String, CaseIterable, Identifiable {
    case none, weather, prayer, event, time, date, battery, water, moon
    var id: String { rawValue }
    var title: String { ["none": "Nothing", "weather": "Weather", "prayer": "Next prayer", "event": "Next event", "time": "Time", "date": "Date", "battery": "Battery", "water": "Water", "moon": "Moon phase"][rawValue]! }
}

enum Provider: String, CaseIterable, Identifiable {
    case claude, gemini
    var id: String { rawValue }
    var title: String { self == .claude ? "Claude" : "Gemini" }
}

/// Settings, saved as they change.
@Observable final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    var shape: NotchShape { didSet { d.set(shape.rawValue, forKey: "shape") } }
    var theme: Theme { didSet { d.set(theme.rawValue, forKey: "theme") } }
    var style: Look { Look(shape: shape, theme: theme) }
    var accent: Accent { didSet { d.set(accent.rawValue, forKey: "accent") } }
    /// Seconds the pointer rests on the notch before it opens.
    var openDelay: Double { didSet { d.set(openDelay, forKey: "openDelay") } }
    var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    var showLyrics: Bool { didSet { d.set(showLyrics, forKey: "showLyrics") } }
    var provider: Provider { didSet { d.set(provider.rawValue, forKey: "provider") } }
    var claudeModel: String { didSet { d.set(claudeModel, forKey: "claudeModel") } }
    var geminiModel: String { didSet { d.set(geminiModel, forKey: "geminiModel") } }
    var translateTo: String { didSet { d.set(translateTo, forKey: "translateTo") } }
    var city: String { didSet { d.set(city, forKey: "city") } }
    var lat: Double { didSet { d.set(lat, forKey: "lat") } }
    var lon: Double { didSet { d.set(lon, forKey: "lon") } }
    var clipLimit: Int { didSet { d.set(clipLimit, forKey: "clipLimit") } }
    var focusMinutes: Int { didSet { d.set(focusMinutes, forKey: "focusMinutes") } }
    var breakMinutes: Int { didSet { d.set(breakMinutes, forKey: "breakMinutes") } }
    var width: NotchWidth { didSet { d.set(width.rawValue, forKey: "width") } }
    var leftWidget: Widget { didSet { d.set(leftWidget.rawValue, forKey: "leftWidget") } }
    var rightWidget: Widget { didSet { d.set(rightWidget.rawValue, forKey: "rightWidget") } }
    var prayers: Bool { didSet { d.set(prayers, forKey: "prayers") } }
    /// Aladhan calculation method (1 = University of Islamic Sciences, Karachi).
    var prayerMethod: Int { didSet { d.set(prayerMethod, forKey: "prayerMethod") } }
    var hanafiAsr: Bool { didSet { d.set(hanafiAsr, forKey: "hanafiAsr") } }
    var prayerAlerts: Bool { didSet { d.set(prayerAlerts, forKey: "prayerAlerts") } }
    var waterGoal: Int { didSet { d.set(waterGoal, forKey: "waterGoal") } }
    /// Minutes between water reminders; 0 turns them off.
    var waterEvery: Int { didSet { d.set(waterEvery, forKey: "waterEvery") } }
    /// Minutes before an event to mention it in the notch; 0 turns it off.
    var eventAlert: Int { didSet { d.set(eventAlert, forKey: "eventAlert") } }
    var chargingAlert: Bool { didSet { d.set(chargingAlert, forKey: "chargingAlert") } }
    /// Pages switched off in Settings (raw values of Tab).
    var hiddenTabs: [String] { didSet { d.set(hiddenTabs, forKey: "hiddenTabs") } }
    var levelHUD: Bool { didSet { d.set(levelHUD, forKey: "levelHUD") } }
    var replaceHUD: Bool { didSet { d.set(replaceHUD, forKey: "replaceHUD") } }
    var volumeClick: Bool { didSet { d.set(volumeClick, forKey: "volumeClick") } }
    var downloads: Bool { didSet { d.set(downloads, forKey: "downloads") } }
    var screenshots: Bool { didSet { d.set(screenshots, forKey: "screenshots") } }
    var privacyDots: Bool { didSet { d.set(privacyDots, forKey: "privacyDots") } }
    var capsLockAlert: Bool { didSet { d.set(capsLockAlert, forKey: "capsLockAlert") } }
    var inputSourceAlert: Bool { didSet { d.set(inputSourceAlert, forKey: "inputSourceAlert") } }
    var bluetoothAlert: Bool { didSet { d.set(bluetoothAlert, forKey: "bluetoothAlert") } }
    var meetingPill: Bool { didSet { d.set(meetingPill, forKey: "meetingPill") } }

    private init() {
        d.register(defaults: ["style": "classic", "accent": "sky", "openDelay": 0.04, "haptics": true, "showLyrics": true,
                              "provider": "claude", "claudeModel": "claude-opus-5-5", "geminiModel": "gemini-flash-latest",
                              "translateTo": "English", "city": "", "lat": 0.0, "lon": 0.0, "clipLimit": 100,
                              "focusMinutes": 25, "breakMinutes": 5, "width": "compact", "leftWidget": "none", "rightWidget": "none",
                              "prayers": true, "prayerMethod": 1, "hanafiAsr": true, "prayerAlerts": true, "waterGoal": 8, "waterEvery": 0, "eventAlert": 10, "chargingAlert": true,
                              "levelHUD": true, "replaceHUD": false, "volumeClick": false, "downloads": true, "screenshots": true, "privacyDots": true, "capsLockAlert": true, "inputSourceAlert": true, "bluetoothAlert": true, "meetingPill": true])
        // Looks before shape and theme were separate settings.
        let old: [String: (NotchShape, Theme)] = ["classic": (.notch, .black), "glass": (.notch, .glassDark), "floating": (.pill, .black),
            "light": (.pill, .glassLight), "glassDark": (.pill, .glassDark), "glassLight": (.pill, .glassLight), "glassBlack": (.pill, .glassDark),
            "clearDark": (.pill, .glassDark), "clearLight": (.pill, .glassLight)]
        let was = old[d.string(forKey: "style") ?? ""]
        shape = d.string(forKey: "shape").flatMap(NotchShape.init(rawValue:)) ?? was?.0 ?? .notch
        // Retired themes move to the closest one still here.
        let retired = ["white": "glassLight", "porcelain": "glassLight", "frostedLight": "glassLight", "aurora": "titanium", "glow": "twilight"]
        let raw = d.string(forKey: "theme").map { retired[$0] ?? $0 }
        theme = raw.flatMap(Theme.init(rawValue:)) ?? was?.1 ?? .black
        accent = Accent(rawValue: d.string(forKey: "accent")!) ?? .sky
        openDelay = d.double(forKey: "openDelay")
        haptics = d.bool(forKey: "haptics")
        showLyrics = d.bool(forKey: "showLyrics")
        provider = Provider(rawValue: d.string(forKey: "provider")!) ?? .claude
        claudeModel = d.string(forKey: "claudeModel")!
        geminiModel = d.string(forKey: "geminiModel")!
        translateTo = d.string(forKey: "translateTo")!
        city = d.string(forKey: "city")!
        lat = d.double(forKey: "lat")
        lon = d.double(forKey: "lon")
        clipLimit = d.integer(forKey: "clipLimit")
        focusMinutes = d.integer(forKey: "focusMinutes")
        breakMinutes = d.integer(forKey: "breakMinutes")
        width = NotchWidth(rawValue: d.string(forKey: "width")!) ?? .compact
        leftWidget = Widget(rawValue: d.string(forKey: "leftWidget")!) ?? .none
        rightWidget = Widget(rawValue: d.string(forKey: "rightWidget")!) ?? .none
        prayers = d.bool(forKey: "prayers")
        prayerMethod = d.integer(forKey: "prayerMethod")
        hanafiAsr = d.bool(forKey: "hanafiAsr")
        prayerAlerts = d.bool(forKey: "prayerAlerts")
        waterGoal = d.integer(forKey: "waterGoal")
        waterEvery = d.integer(forKey: "waterEvery")
        eventAlert = d.integer(forKey: "eventAlert")
        chargingAlert = d.bool(forKey: "chargingAlert")
        hiddenTabs = d.stringArray(forKey: "hiddenTabs") ?? ["tools", "mirror"]
        levelHUD = d.bool(forKey: "levelHUD")
        replaceHUD = d.bool(forKey: "replaceHUD")
        volumeClick = d.bool(forKey: "volumeClick")
        downloads = d.bool(forKey: "downloads")
        screenshots = d.bool(forKey: "screenshots")
        privacyDots = d.bool(forKey: "privacyDots")
        capsLockAlert = d.bool(forKey: "capsLockAlert")
        inputSourceAlert = d.bool(forKey: "inputSourceAlert")
        bluetoothAlert = d.bool(forKey: "bluetoothAlert")
        meetingPill = d.bool(forKey: "meetingPill")
    }
}

/// API keys live in the login keychain, never in preferences.
enum Keychain {
    private static let service = "com.mymaclab.desknotch"

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(v.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

/// ~/Library/Application Support/DeskNotch
let supportDir: URL = {
    let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DeskNotch")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}()

func saveJSON<T: Encodable>(_ value: T, _ name: String) {
    let url = supportDir.appendingPathComponent(name)
    DispatchQueue.global(qos: .utility).async { try? JSONEncoder().encode(value).write(to: url, options: .atomic) }
}

func loadJSON<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
    guard let data = try? Data(contentsOf: supportDir.appendingPathComponent(name)) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
}

/// View-local state, like SwiftUI's @State. The SDK's @State is a compiler macro whose plugin ships only with
/// Xcode; this builds with the command-line tools alone.
@propertyWrapper struct Local<Value>: DynamicProperty {
    final class Box: ObservableObject { @Published var value: Value; init(_ v: Value) { value = v } }
    @StateObject private var box: Box
    init(wrappedValue: @autoclosure @escaping () -> Value) { _box = StateObject(wrappedValue: Box(wrappedValue())) }
    var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }
    var projectedValue: Binding<Value> { Binding(get: { box.value }, set: { box.value = $0 }) }
}
