import IOKit.ps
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
    /// Closed, every theme is plain black like the hardware notch; the theme (and its light colours) shows only open.
    func lightLook(_ p: Prefs) -> Bool { expanded && p.style.isLight }
    /// On the light looks the accent is deepened so it reads against white and pale glass.
    func accent(_ p: Prefs) -> Color {
        let c = p.accent == .artwork && music.artwork != nil ? music.tint : p.accent.fixed
        guard lightLook(p) else { return c }
        return Color(nsColor: NSColor(c).blended(withFraction: 0.32, of: .black) ?? NSColor(c))
    }
}

struct NotchRoot: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var close: () -> Void
    @Namespace private var ns

    private var floating: Bool { prefs.style.floats }
    // Closed around a MacBook's camera there are no flared ears: they would show beside the hardware notch.
    private var flare: CGFloat { floating ? 0 : (m.expanded ? 14 : (m.hidesInCamera ? 0 : 6)) }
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
                            insertion: AnyTransition.depth(blur: 0, scale: 0.96).animation(.easeOut(duration: 0.18).delay(0.06)),
                            // Leaving: fade and settle slightly inward, quickly, with no blur (costly per frame, so it judders).
                            removal: AnyTransition.scale(scale: 0.97, anchor: .top).combined(with: .opacity).animation(.easeOut(duration: 0.15))))
                } else {
                    ClosedNotch(ns: ns)
                        // The pill's contents fade in once the shape has mostly landed.
                        .transition(.asymmetric(insertion: AnyTransition.scale(scale: 0.92).combined(with: .opacity).animation(.easeOut(duration: 0.2).delay(0.12)),
                                                removal: AnyTransition.opacity.animation(.easeIn(duration: 0.08))))
                }
            }
            .frame(width: size.width, height: size.height)
            .padding(.horizontal, flare)
            .clipShape(outline)
            if m.dropTargeted {
                outline.stroke(m.accent(prefs), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + flare * 2, height: size.height)
        .padding(.top, m.floatGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, NotchController.margin)
        .environment(\.colorScheme, m.lightLook(prefs) ? .light : .dark)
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

    private func background(_ outline: NotchOutline) -> some View {
        ThemeFill(theme: prefs.theme, outline: outline, raised: m.expanded, accent: m.accent(prefs),
                  wash: m.expanded && m.tab == .home && m.music.artwork != nil && prefs.theme != .vinyl ? m.music.tint : nil,
                  spinning: m.music.playing)
            // Closed it is plain black like the camera notch; the black fades away as it opens, so the open/close motion is unchanged.
            .overlay(outline.fill(.black).opacity(m.expanded ? 0 : 1).allowsHitTesting(false))
    }
}

/// The notch's surface for each theme. Used by the notch itself and the previews in Settings.
struct ThemeFill: View {
    var theme: Theme
    var outline: NotchOutline
    /// Open: a deeper shadow, as if lifted.
    var raised: Bool
    var accent: Color
    /// A soft wash of the artwork's colour behind the Music page.
    var wash: Color? = nil
    /// Music is playing (Vinyl's sheen turns only then).
    var spinning = false

    var body: some View {
        surface
            .overlay {
                if let wash {
                    RadialGradient(colors: [wash.opacity(theme.isLight ? 0.18 : 0.26), .clear], center: .init(x: 0.18, y: 0.55), startRadius: 0, endRadius: 260)
                        .clipShape(outline).transition(.opacity)
                }
            }
            .shadow(color: .black.opacity(raised ? (theme.isLight ? 0.2 : 0.45) : 0.15), radius: raised ? 26 : 8, y: raised ? 12 : 3)
    }

    @ViewBuilder private var surface: some View {
        switch theme {
        case .black:
            outline.fill(.black).overlay(outline.stroke(.white.opacity(0.07), lineWidth: 0.5))
        case .frostedDark:
            // Android's frosted panels: a heavy, even blur, flat (no rim highlight), toned with the accent colour.
            let light = false
            outline.fill(light ? Material.thickMaterial : Material.ultraThickMaterial)
                .overlay(outline.fill(light ? Color.white.opacity(0.42) : Color(white: 0.1).opacity(0.5)))
                .overlay(outline.fill(accent.opacity(light ? 0.07 : 0.09)))
                .environment(\.colorScheme, light ? .light : .dark)
        case .glassDark, .glassLight:
            // Apple's glass: refraction and a bright catch-light along the rim.
            let light = theme == .glassLight
            Group {
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(.regular.tint(light ? .white.opacity(0.3) : .black.opacity(0.34)), in: outline)
                } else {
                    outline.fill(.ultraThinMaterial).overlay(outline.fill(light ? Color.white.opacity(0.3) : Color.black.opacity(0.34)))
                }
            }
            .environment(\.colorScheme, light ? .light : .dark)
            .overlay(outline.stroke(LinearGradient(colors: [.white.opacity(light ? 0.8 : 0.32), .white.opacity(light ? 0.25 : 0.06)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
        case .twilight:
            TwilightSurface(outline: outline, accent: accent)
        case .nebula, .pearl, .vinyl, .ember, .lagoon, .gold, .titanium:
            // Still, not animated: each theme is drawn at one fixed moment of its design.
            let t = 2.0
            Group {
                switch theme {
                case .nebula: NebulaSurface(outline: outline, t: t)
                case .vinyl: VinylSurface(outline: outline, t: t, spinning: false)
                case .ember: EmberSurface(outline: outline, t: t)
                case .lagoon: LagoonSurface(outline: outline, t: t)
                case .gold: GoldSurface(outline: outline, t: t)
                case .titanium: TitaniumSurface(outline: outline, t: t)
                default: PearlSurface(outline: outline, t: t)
                }
            }
        }
    }
}

/// Black, with a small, faint glow of your accent colour near the top-left that slowly grows and fades (every 20 s).
struct TwilightSurface: View {
    var outline: NotchOutline
    var accent: Color

    var body: some View {
        ZStack {
            outline.fill(.black)
            BreathingGlow(color: NSColor(accent)).clipShape(outline)
            outline.stroke(.white.opacity(0.07), lineWidth: 0.75)
        }
    }
}

/// The glow itself, breathed by Core Animation in the window server: no redraws in the app at all.
struct BreathingGlow: NSViewRepresentable {
    var color: NSColor

    final class Glow: NSView {
        let gradient = CAGradientLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            gradient.type = .radial
            layer?.addSublayer(gradient)
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.6; breathe.toValue = 1
            breathe.duration = 10; breathe.autoreverses = true; breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            gradient.add(breathe, forKey: "breathe")
        }
        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            // A 170 pt circle of colour centred near the top-left, set in from the edges.
            let c = CGPoint(x: bounds.width * 0.12, y: bounds.height * 0.2), r: CGFloat = 170
            gradient.frame = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5); gradient.endPoint = CGPoint(x: 1, y: 1)
            CATransaction.commit()
        }
        func set(_ color: NSColor) {
            gradient.colors = [color.withAlphaComponent(0.38).cgColor, color.withAlphaComponent(0).cgColor]
        }
    }

    func makeNSView(context: Context) -> Glow { Glow() }
    func updateNSView(_ v: Glow, context: Context) { v.set(color) }
}

/// Slow-moving violet, indigo and teal, like a nebula, darkened enough for white text.
struct NebulaSurface: View {
    var outline: NotchOutline
    var t: Double

    var body: some View {
        let a = sin(t * 0.35) * 0.18, b = cos(t * 0.27) * 0.18
        ZStack {
            if #available(macOS 15.0, *) {
                MeshGradient(width: 3, height: 3, points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [Float(0.5 + a), Float(0.5 + b)], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ], colors: [
                    Color(red: 0.1, green: 0.05, blue: 0.25), Color(red: 0.32, green: 0.1, blue: 0.5), Color(red: 0.05, green: 0.12, blue: 0.3),
                    Color(red: 0.05, green: 0.3, blue: 0.4), Color(red: 0.45, green: 0.15, blue: 0.55), Color(red: 0.12, green: 0.08, blue: 0.35),
                    Color(red: 0.04, green: 0.06, blue: 0.18), Color(red: 0.1, green: 0.25, blue: 0.45), Color(red: 0.2, green: 0.06, blue: 0.3)
                ])
                .clipShape(outline)
                .drawingGroup()
            } else {
                outline.fill(LinearGradient(colors: [Color(red: 0.2, green: 0.08, blue: 0.4), Color(red: 0.05, green: 0.25, blue: 0.4)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            outline.fill(.black.opacity(0.3))
            outline.stroke(.white.opacity(0.12), lineWidth: 0.75)
        }
    }
}

/// Pure black with a polished gold rim; every few seconds a glint of light runs along it.
struct GoldSurface: View {
    var outline: NotchOutline
    var t: Double
    static let gold = [Color(red: 0.55, green: 0.4, blue: 0.16), Color(red: 1, green: 0.86, blue: 0.5), Color(red: 0.72, green: 0.55, blue: 0.22),
                       Color(red: 0.95, green: 0.8, blue: 0.45), Color(red: 0.55, green: 0.4, blue: 0.16)]

    var body: some View {
        // The glint crosses in 1.6 s, then rests for 3.4 s.
        let phase = t.truncatingRemainder(dividingBy: 5) / 1.6
        let x = phase <= 1 ? -0.3 + phase * 1.6 : 2
        ZStack {
            outline.fill(.black)
            // A faint warm glow just inside the rim.
            outline.stroke(Color(red: 1, green: 0.8, blue: 0.4).opacity(0.28), lineWidth: 12).blur(radius: 9).clipShape(outline)
            outline.stroke(LinearGradient(colors: Self.gold, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.8)
            outline.stroke(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.95), location: 0.5), .init(color: .clear, location: 1)],
                                          startPoint: UnitPoint(x: x - 0.12, y: 0), endPoint: UnitPoint(x: x + 0.12, y: 1)), lineWidth: 1.6)
        }
        .drawingGroup()
    }
}

/// Brushed titanium: graphite with fine horizontal grain, a metallic rim, and a soft highlight drifting across.
struct TitaniumSurface: View {
    var outline: NotchOutline
    var t: Double

    var body: some View {
        // The highlight crosses slowly, rests, and comes back the other way.
        let x = 0.5 + 0.75 * sin(t * 0.25)
        ZStack {
            outline.fill(LinearGradient(colors: [Color(red: 0.2, green: 0.2, blue: 0.21), Color(red: 0.1, green: 0.1, blue: 0.11)], startPoint: .top, endPoint: .bottom))
            // Brushed grain: thin horizontal lines of slightly varying brightness.
            Canvas { ctx, size in
                var y: CGFloat = 0, i = 0.0
                while y < size.height {
                    let a = 0.025 + 0.025 * abs(sin(i * 12.9898).truncatingRemainder(dividingBy: 1))
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)), with: .color(.white.opacity(a)))
                    y += 1.6; i += 1
                }
            }
            .clipShape(outline)
            // The travelling highlight.
            outline.fill(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.1), location: 0.5), .init(color: .clear, location: 1)],
                                        startPoint: UnitPoint(x: x - 0.35, y: 0), endPoint: UnitPoint(x: x + 0.35, y: 1)))
            outline.stroke(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.35), Color(white: 0.6), Color(white: 0.3)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
        }
        .drawingGroup()
    }
}

/// A record: fine grooves centred behind the artwork, and a light sheen that turns while music plays.
struct VinylSurface: View {
    var outline: NotchOutline
    var t: Double
    var spinning: Bool

    var body: some View {
        ZStack {
            outline.fill(Color(red: 0.06, green: 0.06, blue: 0.065))
            Canvas { ctx, size in
                let c = CGPoint(x: 72, y: size.height * 0.52)
                var r: CGFloat = 52
                while r < size.width * 1.1 {
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                               with: .color(.white.opacity(r.truncatingRemainder(dividingBy: 18) < 3 ? 0.06 : 0.03)), lineWidth: 0.6)
                    r += 3
                }
            }
            .clipShape(outline)
            // The sheen: two soft light wedges catching on the grooves.
            AngularGradient(colors: [.clear, .white.opacity(0.09), .clear, .clear, .white.opacity(0.06), .clear],
                            center: UnitPoint(x: 0.11, y: 0.52), angle: .degrees(spinning ? t * 40 : 20))
                .clipShape(outline)
            outline.stroke(.white.opacity(0.1), lineWidth: 0.75)
        }
        .drawingGroup()
    }
}

/// Charcoal with heat rising from the bottom edge, slowly breathing.
struct EmberSurface: View {
    var outline: NotchOutline
    var t: Double

    var body: some View {
        let breath = 0.5 + 0.12 * sin(t * 0.9) + 0.05 * sin(t * 2.3)
        ZStack {
            outline.fill(Color(red: 0.08, green: 0.067, blue: 0.063))
            outline.fill(RadialGradient(colors: [Color(red: 1, green: 0.48, blue: 0.1).opacity(breath), Color(red: 1, green: 0.24, blue: 0.18).opacity(breath * 0.5), .clear],
                                        center: UnitPoint(x: 0.5 + 0.08 * sin(t * 0.3), y: 1.35), startRadius: 10, endRadius: 330))
            outline.fill(LinearGradient(colors: [.clear, Color(red: 1, green: 0.55, blue: 0.2).opacity(breath * 0.35)], startPoint: .center, endPoint: .bottom))
            outline.stroke(LinearGradient(colors: [.white.opacity(0.06), Color(red: 1, green: 0.5, blue: 0.2).opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9)
        }
        .drawingGroup()
    }
}

/// Deep teal water with soft patches of sunlight drifting across, like light on a lagoon floor.
struct LagoonSurface: View {
    var outline: NotchOutline
    var t: Double

    var body: some View {
        ZStack {
            outline.fill(LinearGradient(colors: [Color(red: 0.02, green: 0.3, blue: 0.34), Color(red: 0.01, green: 0.16, blue: 0.22)],
                                        startPoint: .top, endPoint: .bottom))
            // An overlay, so the fixed-size patches never make the notch taller than its shape.
            Color.clear.overlay {
                ZStack {
                    ForEach(0..<4, id: \.self) { i in
                        let d = Double(i)
                        Ellipse()
                            .fill(Color(red: 0.45, green: 0.95, blue: 0.88).opacity(0.22))
                            .frame(width: 200, height: 70)
                            .rotationEffect(.degrees(20 * sin(t * 0.2 + d)))
                            .offset(x: 260 * sin(t * (0.11 + d * 0.03) + d * 1.7), y: 40 * cos(t * (0.17 + d * 0.02) + d))
                    }
                }
                .blur(radius: 26)
            }
            .drawingGroup()
            .clipShape(outline)
            outline.stroke(LinearGradient(colors: [Color(red: 0.6, green: 1, blue: 0.95).opacity(0.45), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
        }
    }
}

/// Near-white with a pastel, mother-of-pearl sheen that turns slowly.
struct PearlSurface: View {
    var outline: NotchOutline
    var t: Double

    var body: some View {
        ZStack {
            outline.fill(Color(white: 0.97))
            outline.fill(AngularGradient(colors: [Color(red: 1, green: 0.8, blue: 0.86), Color(red: 0.82, green: 0.8, blue: 1), Color(red: 0.75, green: 0.95, blue: 0.9),
                                                  Color(red: 1, green: 0.9, blue: 0.78), Color(red: 1, green: 0.8, blue: 0.86)],
                                         center: UnitPoint(x: 0.5 + sin(t * 0.3) * 0.2, y: 0.5), angle: .degrees(t * 12)))
                .opacity(0.4)
            // A glossy band across the top.
            outline.fill(LinearGradient(colors: [.white.opacity(0.7), .clear], startPoint: .top, endPoint: .center))
            outline.stroke(LinearGradient(colors: [.white, Color(white: 0.85)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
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
                        Image(systemName: m.weather.symbol).symbolRenderingMode(m.lightLook(prefs) ? .hierarchical : .multicolor)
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
            case .moon:
                TimelineView(.periodic(from: .now, by: 3600)) { ctx in
                    let p = Moon.phase(ctx.date)
                    HStack(spacing: 4) {
                        Image(systemName: p.symbol).symbolRenderingMode(.hierarchical)
                        Text(p.name)
                    }
                }
            }
        }
        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        .foregroundStyle(.primary.opacity(0.9))
        .lineLimit(1)
    }
}

/// The moon's phase, worked out from the date (no network): days since a known new moon, over the 29.53-day cycle.
enum Moon {
    static func age(_ date: Date) -> Double {
        let newMoon = Date(timeIntervalSince1970: 947_182_440) // 6 Jan 2000, 18:14 UTC
        let cycle = 29.530588853
        let days = date.timeIntervalSince(newMoon) / 86_400
        return (days.truncatingRemainder(dividingBy: cycle) + cycle).truncatingRemainder(dividingBy: cycle)
    }
    static func phase(_ date: Date) -> (name: String, symbol: String) {
        let i = Int((age(date) / 29.530588853 * 8).rounded()) % 8
        return [("New", "moonphase.new.moon"), ("Waxing", "moonphase.waxing.crescent"), ("First quarter", "moonphase.first.quarter"),
                ("Waxing", "moonphase.waxing.gibbous"), ("Full", "moonphase.full.moon"), ("Waning", "moonphase.waning.gibbous"),
                ("Last quarter", "moonphase.last.quarter"), ("Waning", "moonphase.waning.crescent")][i]
    }
}

func clock(_ seconds: Double) -> String {
    let s = Int(seconds.rounded(.up))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

/// A lively level meter for the closed notch. Real levels would need permission to record the Mac's audio,
/// so it moves to an organic rhythm while music plays and settles when paused.
/// A lively level meter for the closed notch. The bars are animated by Core Animation in the window server, so
/// a song playing costs the app nothing between track changes (a SwiftUI timeline here redrew the pill 30 times
/// a second).
struct Bars: NSViewRepresentable {
    var playing: Bool
    var color: Color

    final class Meter: NSView {
        let bars = (0..<4).map { _ in CALayer() }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for b in bars { b.cornerRadius = 1.5; b.anchorPoint = CGPoint(x: 0.5, y: 0.5); layer?.addSublayer(b) }
        }
        required init?(coder: NSCoder) { nil }
        override func layout() {
            super.layout()
            for (i, b) in bars.enumerated() {
                b.bounds = CGRect(x: 0, y: 0, width: 3, height: bounds.height)
                b.position = CGPoint(x: 1.5 + CGFloat(i) * 5.5, y: bounds.midY)
            }
        }
        func update(playing: Bool, color: CGColor) {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (i, b) in bars.enumerated() {
                b.backgroundColor = color
                if playing {
                    guard b.animation(forKey: "level") == nil else { continue }
                    let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                    // Each bar has its own rhythm, so together they never look like a loop.
                    let pattern: [[Double]] = [[0.35, 1, 0.5, 0.85, 0.3], [0.8, 0.4, 1, 0.55, 0.9], [0.5, 0.9, 0.35, 1, 0.6], [0.9, 0.5, 0.75, 0.3, 1]]
                    a.values = (pattern[i] + [pattern[i][0]]).map { NSNumber(value: $0) }
                    a.duration = [1.1, 0.9, 1.3, 1.0][i]
                    a.repeatCount = .infinity
                    a.calculationMode = .cubic
                    b.add(a, forKey: "level")
                } else {
                    b.removeAnimation(forKey: "level")
                    b.transform = CATransform3DMakeScale(1, 0.22, 1)
                }
            }
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Meter { Meter() }
    func updateNSView(_ v: Meter, context: Context) { v.update(playing: playing, color: NSColor(color).cgColor) }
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
    /// The pointer is over the bottom strip: show the page bar instead of the dots.
    @Local private var barShown = false
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: m.pillBelowCamera ? 0 : m.notch.width)
                status.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: m.topBar)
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
            // The old page drifts off and fades fast, so the two never sit muddled on top of each other; the new one
            // glides in on the page spring. No blur: it's costly per frame and stutters.
            // Pages cross-fade where they are, drifting a few points the way you're going.
            // After a swipe the travel is long, so the new page carries on the way your fingers went.
            .transition(.asymmetric(insertion: AnyTransition.offset(x: m.travel * m.direction).combined(with: .opacity).animation(Motion.page),
                                    removal: AnyTransition.offset(x: -m.travel * m.direction).combined(with: .opacity).animation(.easeOut(duration: 0.16))))
            .offset(x: m.bounce + m.drag)
            .opacity(1 - min(abs(m.drag) / 260, 0.3))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.horizontal, 26)
            .padding(.top, 12)
            .padding(.bottom, 6)

            dots.frame(height: NotchModel.dotsHeight, alignment: .top)
        }
        .overlay { EdgeArrows() }
    }

    /// The page's name (the date is in the status on the right).
    private var title: some View {
        Group {
            Text(m.tab.title)
        }
        .font(.system(size: 16, weight: .bold))
        .id(m.tab)
        .transition(.asymmetric(insertion: .offset(x: 10 * m.direction).combined(with: .opacity),
                                removal: AnyTransition.opacity.animation(.easeOut(duration: 0.1))))
        .lineLimit(1)
    }

    /// One dot per page; the current one stretches into a bar. Click to go, hover for the name.
    /// Page dots that become the page bar when the pointer reaches the bottom: every page as a small icon,
    /// the current one lit in its own colour, so you can see what's there and jump straight to it.
    private var dots: some View {
        ZStack(alignment: .top) {
            if barShown { pageBar.transition(.scale(scale: 0.6, anchor: .top).combined(with: .opacity)) }
            else { pageDots.padding(.top, 5).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onHover { on in withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) { barShown = on } }
    }

    private var pageDots: some View {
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

    private var pageBar: some View {
        HStack(spacing: 2) {
            ForEach(m.tabs) { t in
                let on = m.tab == t
                Button { m.go(t) } label: {
                    Image(systemName: t.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? AnyShapeStyle(t.color) : AnyShapeStyle(.primary.opacity(0.45)))
                        .frame(width: 30, height: 22)
                        .background {
                            if on { Capsule().fill(t.color.opacity(0.18)).matchedGeometryEffect(id: "pageBar", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(t.title)
            }
        }
        .padding(2)
        .background(.primary.opacity(0.06), in: Capsule())
        .animation(Motion.page, value: m.tab)
    }

    private var status: some View {
        HStack(spacing: 10) {
            BatteryRing()
            TimelineView(.everyMinute) { ctx in
                HStack(spacing: 6) {
                    Text(ctx.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        .foregroundStyle(.primary.opacity(0.55))
                    Text(ctx.date, format: .dateTime.hour().minute()).fontWeight(.semibold)
                }
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .lineLimit(1).fixedSize()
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

/// The battery as a small ring: green while charging, amber when low. Hidden on Macs without one.
struct BatteryRing: View {
    var body: some View {
        TimelineView(.everyMinute) { _ in
            if let b = Battery.read() {
                // On the charger (charging or already full) reads green with a bolt.
                let plugged = b.charging || (IOPSGetProvidingPowerSourceType(nil)?.takeRetainedValue() as String?) == kIOPMACPowerKey
                let tint: Color = plugged ? .green : b.percent <= 20 ? .orange : .primary.opacity(0.7)
                ZStack {
                    Circle().stroke(.primary.opacity(0.15), lineWidth: 2)
                    Circle().trim(from: 0, to: CGFloat(b.percent) / 100).stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if plugged { Image(systemName: "bolt.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(tint) }
                }
                .frame(width: 15, height: 15)
                .help("Battery \(b.percent)%\(b.charging ? ", charging" : plugged ? ", on power" : "")")
            }
        }
    }
}

/// Faint arrows at the left and right edges to step between pages. Only the arrows take clicks: the space between
/// them must never sit over the page's own buttons.
struct EdgeArrows: View {
    @Environment(NotchModel.self) private var m

    var body: some View {
        let all = m.tabs, i = all.firstIndex(of: m.tab) ?? 0
        HStack(spacing: 0) {
            arrow("chevron.left", step: -1, shown: i > 0)
            Color.clear.allowsHitTesting(false)
            arrow("chevron.right", step: 1, shown: i < all.count - 1)
        }
        .padding(.horizontal, 2)
        .padding(.top, 20)
    }

    @ViewBuilder private func arrow(_ name: String, step: Int, shown: Bool) -> some View {
        if shown { EdgeArrow(name: name, step: step) }
        else { Color.clear.frame(width: EdgeArrow.width).allowsHitTesting(false) }
    }
}

/// One side arrow. Its hover and click area is much bigger than the glyph (it fills the page's side margin, never
/// the page), and hovering eases in a round backing while the arrow brightens and slides in towards the page.
struct EdgeArrow: View {
    @Environment(NotchModel.self) private var m
    static let width: CGFloat = 22
    var name: String
    var step: Int
    @Local private var hover = false

    var body: some View {
        Button { m.page(step) } label: {
            Image(systemName: name).font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.primary.opacity(hover ? 0.85 : 0.3))
                .frame(width: 22, height: 22)
                .background(.primary.opacity(hover ? 0.12 : 0), in: Circle())
                .scaleEffect(hover ? 1 : 0.85)
                // Arrow and its circle slide inward, towards the page, as you reach for them.
                .offset(x: hover ? CGFloat(-step) * 4 : 0)
                .frame(width: Self.width, height: 80)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressable())
        .onHover { on in withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { hover = on } }
        .help(step < 0 ? "Previous page" : "Next page")
    }
}

/// A hairline between the two halves of a page.
struct ColumnRule: View {
    var body: some View { Rectangle().fill(.primary.opacity(0.1)).frame(width: 1).padding(.vertical, 4) }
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
