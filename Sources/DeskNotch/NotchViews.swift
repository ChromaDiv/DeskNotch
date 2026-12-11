import SwiftUI
import UniformTypeIdentifiers

/// The notch outline: square shoulders that flare into the menu bar at the top (like the camera housing) and
/// rounded corners at the bottom. Floating style is a plain rounded pill. Both radii animate, so it morphs.
struct NotchOutline: Shape {
    var flare: CGFloat
    var radius: CGFloat
    var floating: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        if floating { return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r) }
        let t = flare, b = min(radius, (r.height - t) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY + t), control: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + t, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + t + b, y: r.maxY), control: CGPoint(x: r.minX + t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - t, y: r.maxY - b), control: CGPoint(x: r.maxX - t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - t, y: r.minY))
        p.closeSubpath()
        return p
    }
}

extension NotchModel {
    /// On the light looks the accent is deepened so it reads against white and pale glass.
    func accent(_ p: Prefs) -> Color {
        let c = p.accent == .artwork && music.artwork != nil ? music.tint : p.accent.fixed
        guard p.style.isLight else { return c }
        return Color(nsColor: NSColor(c).blended(withFraction: 0.32, of: .black) ?? NSColor(c))
    }
}

struct NotchRoot: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var close: () -> Void
    @Namespace private var ns

    private var floating: Bool { prefs.style.floats }
    private var flare: CGFloat { floating ? 0 : (m.expanded ? 14 : 6) }
    private var radius: CGFloat {
        if floating { return m.expanded ? 28 : m.size.height / 2 }
        return m.expanded ? 30 : 11
    }

    var body: some View {
        @Bindable var m = m
        let size = m.size
        let outline = NotchOutline(flare: flare, radius: radius, floating: floating)
        ZStack(alignment: .top) {
            background(outline)
            ZStack {
                if m.expanded {
                    OpenNotch(close: close, ns: ns)
                        .transition(.asymmetric(
                            insertion: AnyTransition.depth(blur: 8, scale: 0.92).animation(.spring(response: 0.42, dampingFraction: 0.74).delay(0.07)),
                            removal: AnyTransition.depth(blur: 6, scale: 0.96).animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.16))))
                } else {
                    ClosedNotch(ns: ns)
                        .transition(.asymmetric(insertion: AnyTransition.depth(blur: 4, scale: 0.85).animation(.spring(response: 0.3, dampingFraction: 0.7).delay(0.06)),
                                                removal: AnyTransition.opacity.animation(.easeIn(duration: 0.08))))
                }
            }
            .frame(width: size.width, height: size.height)
            .modifier(Legible(style: prefs.style))
            .padding(.horizontal, flare)
            .clipShape(outline)
            if m.dropTargeted {
                outline.stroke(m.accent(prefs), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + flare * 2, height: size.height)
        .padding(.top, floating ? 6 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, NotchController.margin)
        .environment(\.colorScheme, prefs.style.isLight ? .light : .dark)
        .onDrop(of: [.fileURL], isTargeted: $m.dropTargeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { self.m.shelf.add([url]); self.m.tab = .shelf }
                }
            }
            return true
        }
        .animation(Motion.page, value: m.tab)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: prefs.width)
        .animation(Motion.page, value: m.bodyHeight)
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: m.earWidth)
        .animation(.snappy, value: m.dropTargeted)
        .onChange(of: m.music.track) { _, t in m.lyrics.load(t) }
        .onAppear { m.lyrics.load(m.music.track) }
    }

    @ViewBuilder private func background(_ outline: NotchOutline) -> some View {
        let shadow = Color.black.opacity(m.expanded ? 0.55 : 0)
        switch prefs.style {
        case .classic:
            outline.fill(.black)
                .overlay {
                    // A soft wash of the artwork's colour while music plays.
                    if m.expanded && m.music.artwork != nil && m.tab == .home {
                        RadialGradient(colors: [m.music.tint.opacity(0.28), .clear], center: .init(x: 0.18, y: 0.55), startRadius: 0, endRadius: 260)
                            .clipShape(outline).transition(.opacity)
                    }
                }
                .shadow(color: shadow, radius: 22, y: 10)
        case .glass:
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular.tint(.black.opacity(0.42)), in: outline)
                    .shadow(color: shadow.opacity(0.6), radius: 22, y: 10)
            } else {
                outline.fill(.ultraThickMaterial).overlay(outline.fill(.black.opacity(0.35)))
                    .shadow(color: shadow, radius: 22, y: 10)
            }
        case .floating:
            outline.fill(Color(white: 0.035))
                .overlay(outline.stroke(.white.opacity(0.09), lineWidth: 1))
                .shadow(color: .black.opacity(m.expanded ? 0.5 : 0.3), radius: m.expanded ? 24 : 8, y: m.expanded ? 12 : 3)
        case .light:
            outline.fill(Color(white: 0.975))
                .overlay(outline.stroke(.black.opacity(0.08), lineWidth: 0.5))
                .shadow(color: .black.opacity(m.expanded ? 0.22 : 0.14), radius: m.expanded ? 26 : 8, y: m.expanded ? 12 : 3)
        case .glassDark, .glassLight, .glassBlack, .clearDark, .clearLight:
            let light = prefs.style.isLight
            let clear = prefs.style.isClear
            // How much colour is laid over the glass: clear looks keep just enough for text to sit on.
            let tint: Color = switch prefs.style {
            case .glassBlack: .black.opacity(0.62)
            case .clearDark: .black.opacity(0.26)
            case .clearLight: .white.opacity(0.3)
            default: light ? .white.opacity(0.28) : .black.opacity(0.3)
            }
            Group {
                if #available(macOS 26.0, *) {
                    // Clear glass alone barely blurs what's behind it; a thin frost under it keeps text readable
                    // over busy windows while the wallpaper's colour still comes through.
                    if clear {
                        ZStack {
                            outline.fill(.ultraThinMaterial).opacity(0.85)
                            Color.clear.glassEffect(.clear.tint(tint), in: outline)
                        }
                    }
                    else { Color.clear.glassEffect(.regular.tint(tint), in: outline) }
                } else {
                    outline.fill(clear ? .ultraThinMaterial : light ? .regularMaterial : .ultraThinMaterial).overlay(outline.fill(tint))
                }
            }
            // A hairline catch-light on the rim, as on the Mac's own glass.
            .overlay(outline.stroke(LinearGradient(colors: [.white.opacity(light ? 0.7 : 0.28), .white.opacity(light ? 0.25 : 0.06)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
            .shadow(color: .black.opacity(m.expanded ? (light ? 0.18 : 0.35) : 0.15), radius: m.expanded ? 26 : 8, y: m.expanded ? 12 : 3)
        }
    }
}

/// On the see-through looks, a soft halo behind every glyph keeps text readable over busy or same-coloured
/// wallpaper; the other looks have enough of a backing already.
struct Legible: ViewModifier {
    var style: NotchStyle
    func body(content: Content) -> some View {
        if style.isClear {
            content
                .shadow(color: style.isLight ? .white.opacity(0.85) : .black.opacity(0.7), radius: 1.2)
                .shadow(color: style.isLight ? .white.opacity(0.45) : .black.opacity(0.35), radius: 5)
        } else {
            content
        }
    }
}

// MARK: closed

/// The closed notch: invisible on a notched screen until something is going on. Then an ear on each side of the
/// camera: artwork and a level meter while music plays, a countdown while a timer runs, a short message, or
/// the widgets you picked (weather, next prayer, time, battery, water).
struct ClosedNotch: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var ns: Namespace.ID

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: m.earWidth, alignment: .leading)
            Spacer(minLength: 0)
            right.frame(width: m.earWidth, alignment: .trailing)
        }
        .padding(.horizontal, m.earWidth > 0 ? 12 : 0)
        .frame(maxHeight: .infinity)
        .animation(.spring(response: 0.38, dampingFraction: 0.75), value: m.activity)
        .animation(.spring(response: 0.38, dampingFraction: 0.75), value: m.toast)
        .animation(.snappy, value: m.privacyDot)
    }

    private var pop: AnyTransition { .scale(scale: 0.4).combined(with: .opacity) }

    @ViewBuilder private var left: some View {
        if let t = m.toast {
            if let img = t.image {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 30, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).transition(pop)
            } else {
                Image(systemName: t.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(m.accent(prefs))
                    .symbolEffect(.bounce, value: t.text).transition(pop)
            }
        } else {
            switch m.activity {
            case .level:
                Image(systemName: m.level.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
                    .contentTransition(.symbolEffect(.replace)).frame(width: 22).transition(pop)
            case .music:
                Artwork(image: m.music.artwork, size: 22, corner: 6).matchedGeometryEffect(id: "art", in: ns).transition(pop)
            case .timer:
                Image(systemName: m.focus.running ? (m.focus.phase == .focus ? "timer" : "cup.and.saucer.fill")
                                  : m.clocks.timerRunning ? "hourglass" : "stopwatch.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(m.accent(prefs)).transition(pop)
            case .meeting:
                HStack(spacing: 5) {
                    Circle().fill(m.calendar.soon?.color ?? m.accent(prefs)).frame(width: 7, height: 7)
                    Image(systemName: m.calendar.soon?.link != nil ? "video.fill" : "calendar").font(.system(size: 12, weight: .semibold))
                }
                .transition(pop)
            case .download:
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(m.accent(prefs))
                    .symbolEffect(.pulse, options: .repeating).transition(pop)
            case .none:
                WidgetView(widget: prefs.leftWidget).transition(pop)
            }
        }
    }

    @ViewBuilder private var right: some View {
        HStack(spacing: 5) {
            rightContent
            if m.privacyDot { PrivacyDots() }
        }
    }

    @ViewBuilder private var rightContent: some View {
        if let t = m.toast {
            Text(t.text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8).transition(pop)
        } else {
            switch m.activity {
            case .level:
                GeometryReader { g in
                    Capsule().fill(.primary.opacity(0.18))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.primary).frame(width: g.size.width * (m.level.muted ? 0 : m.level.level))
                        }
                }
                .frame(width: 40, height: 5)
                .animation(.snappy(duration: 0.15), value: m.level.level)
                .transition(pop)
            case .music:
                Bars(playing: m.music.playing, color: m.accent(prefs)).frame(width: 18, height: 14).transition(pop)
            case .timer:
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let v = m.focus.running ? m.focus.remaining(at: ctx.date)
                        : m.clocks.timerRunning ? m.clocks.timerLeft(at: ctx.date) : m.clocks.elapsed(at: ctx.date).rounded(.down)
                    Text(clock(v)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(m.accent(prefs)).contentTransition(.numericText(countsDown: !m.clocks.stopwatchRunning || m.focus.running))
                        .animation(.snappy, value: Int(v))
                }
                .transition(pop)
            case .meeting:
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    if let e = m.calendar.soon {
                        let mins = Int((e.start.timeIntervalSince(ctx.date) / 60).rounded(.up))
                        Text(mins > 0 ? "in \(mins)m" : "Now").font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(mins > 0 ? Color.primary : m.accent(prefs))
                            .help(e.title)
                    }
                }
                .transition(pop)
            case .download:
                if let d = m.downloads.active.first {
                    if let f = d.fraction {
                        Text("\(Int(f * 100))%").font(.system(size: 12, weight: .semibold).monospacedDigit()).contentTransition(.numericText())
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: d.bytes, countStyle: .file)).font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            case .none:
                WidgetView(widget: prefs.rightWidget).transition(pop)
            }
        }
    }
}

/// Green while an app uses the camera, orange while one uses the microphone, as macOS does.
struct PrivacyDots: View {
    @Environment(NotchModel.self) private var m
    var body: some View {
        HStack(spacing: 3) {
            if m.privacy.camera { Circle().fill(Color.green).frame(width: 6, height: 6).help("An app is using the camera") }
            if m.privacy.mic { Circle().fill(Color.orange).frame(width: 6, height: 6).help("An app is using the microphone") }
        }
        .transition(.scale.combined(with: .opacity))
    }
}

/// One small reading for the closed notch.
struct WidgetView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var widget: Widget

    var body: some View {
        Group {
            switch widget {
            case .none: EmptyView()
            case .weather:
                if let t = m.weather.temp {
                    HStack(spacing: 4) {
                        Image(systemName: m.weather.symbol).symbolRenderingMode(prefs.style.isLight ? .hierarchical : .multicolor)
                        Text("\(Int(t.rounded()))°")
                    }
                }
            case .prayer:
                TimelineView(.everyMinute) { ctx in
                    if let n = m.prayer.next(after: ctx.date) {
                        HStack(spacing: 4) {
                            Image(systemName: "moon.stars.fill").foregroundStyle(m.accent(prefs))
                            Text(n.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                        }
                        .help("\(n.name) at \(n.date.formatted(date: .omitted, time: .shortened))")
                    }
                }
            case .event:
                if let e = m.calendar.events.first(where: { !$0.allDay }) {
                    HStack(spacing: 4) {
                        Circle().fill(e.color).frame(width: 6, height: 6)
                        Text(e.start, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                    }
                    .help(e.title)
                }
            case .time:
                TimelineView(.everyMinute) { ctx in Text(ctx.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
            case .date:
                TimelineView(.everyMinute) { ctx in Text(ctx.date, format: .dateTime.weekday(.abbreviated).day()) }
            case .battery:
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    if let b = Battery.read() {
                        HStack(spacing: 4) {
                            Image(systemName: b.charging ? "battery.100percent.bolt" : (b.percent > 60 ? "battery.75percent" : b.percent > 25 ? "battery.50percent" : "battery.25percent"))
                                .foregroundStyle(b.percent <= 20 && !b.charging ? .red : .primary.opacity(0.85))
                            Text("\(b.percent)%")
                        }
                    }
                }
            case .water:
                HStack(spacing: 4) {
                    Image(systemName: "drop.fill").foregroundStyle(Color(red: 0.35, green: 0.72, blue: 1))
                    Text("\(m.water.count)/\(prefs.waterGoal)")
                }
            }
        }
        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        .foregroundStyle(.primary.opacity(0.9))
        .lineLimit(1)
    }
}

func clock(_ seconds: Double) -> String {
    let s = Int(seconds.rounded(.up))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

/// A lively level meter for the closed notch. Real levels would need permission to record the Mac's audio,
/// so it moves to an organic rhythm while music plays and settles when paused.
struct Bars: View {
    var playing: Bool
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    let phase = Double(i) * 1.7
                    let h = playing ? 0.3 + 0.7 * abs(sin(t * (3.1 + Double(i) * 0.9) + phase) * cos(t * 1.3 + phase)) : 0.22
                    Capsule().fill(color.gradient).frame(width: 3, height: 14 * h)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.easeOut(duration: 0.12), value: playing)
        }
    }
}

struct Artwork: View {
    var image: NSImage?
    var size: CGFloat
    var corner: CGFloat
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
            else {
                LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                    .overlay(Image(systemName: "music.note").font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white.opacity(0.5)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

// MARK: open

struct OpenNotch: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var close: () -> Void
    var ns: Namespace.ID
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: m.notch.width)
                status.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: max(m.notch.height, NotchModel.barHeight))
            // A floating pill's round corners would clip the title and buttons: sit them lower and further in.
            .padding(.top, prefs.style.floats ? NotchModel.floatInset : 0)
            .padding(.horizontal, prefs.style.floats ? 26 : 22)

            ZStack {
                switch m.tab {
                case .home: HomeView(ns: ns)
                case .day: DayView()
                case .today: PrayerView()
                case .water: WaterView()
                case .shelf: ShelfView()
                case .clipboard: ClipboardView()
                case .ask: AskView(close: close)
                case .focus: FocusView()
                case .tools: ToolsView()
                case .mirror: MirrorView()
                }
            }
            .id(m.tab)
            .transition(.asymmetric(insertion: .depth(x: 64 * m.direction, blur: 8, scale: 0.98),
                                    removal: .depth(x: -40 * m.direction, blur: 6, scale: 0.98)))
            .offset(x: m.bounce + m.drag)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 26)
            .padding(.top, 12)
            .padding(.bottom, 6)

            dots.frame(height: NotchModel.dotsHeight, alignment: .top)
        }
    }

    /// The page's name; Today shows the date instead.
    private var title: some View {
        Group {
            if m.tab == .day {
                TimelineView(.everyMinute) { ctx in Text(ctx.date, format: .dateTime.weekday(.wide).day().month(.wide)) }
            } else {
                Text(m.tab.title)
            }
        }
        .font(.system(size: 16, weight: .bold))
        .id(m.tab)
        .transition(.depth(x: 10 * m.direction, blur: 4, scale: 0.98))
        .lineLimit(1)
    }

    /// One dot per page; the current one stretches into a bar. Click to go, hover for the name.
    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(m.tabs) { t in
                Button { m.go(t) } label: {
                    Capsule()
                        .fill(m.tab == t ? AnyShapeStyle(.primary.opacity(0.9)) : AnyShapeStyle(.primary.opacity(0.28)))
                        .frame(width: m.tab == t ? 18 : 6, height: 6)
                        .padding(.vertical, 6).padding(.horizontal, 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(t.title)
            }
        }
        .animation(Motion.page, value: m.tab)
    }

    private var status: some View {
        HStack(spacing: 10) {
            TimelineView(.everyMinute) { ctx in
                Text(ctx.date, format: .dateTime.hour().minute())
                    .font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.primary.opacity(0.7))
            }
            Button { AppDelegate.shared.showSettings() } label: {
                Image(systemName: "gearshape").font(.system(size: 12, weight: .medium)).foregroundStyle(.primary.opacity(0.55))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(Pressable())
            .help("Settings")
        }
    }
}

/// Buttons that dip when pressed and brighten on hover, quick enough to feel physical.
struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { PressableBody(configuration: configuration) }
    private struct PressableBody: View {
        let configuration: ButtonStyleConfiguration
        @Local private var hover = false
        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.88 : (hover ? 1.06 : 1))
                .brightness(hover ? 0.12 : 0)
                .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.15), value: hover)
                .onHover { hover = $0 }
        }
    }
}
