import SwiftUI

struct HomeView: View {
    @Environment(NotchModel.self) private var m
    var ns: Namespace.ID

    var body: some View {
        NowPlaying(ns: ns).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NowPlaying: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var ns: Namespace.ID

    var body: some View {
        if let track = m.music.track {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 20) {
                    HStack(spacing: 16) {
                        Artwork(image: m.music.artwork, size: 80, corner: 16)
                            .matchedGeometryEffect(id: "art", in: ns)
                            .shadow(color: m.music.tint.opacity(0.5), radius: 16, y: 5)
                            .scaleEffect(m.music.playing ? 1 : 0.94)
                            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: m.music.playing)
                            .onTapGesture { m.music.openPlayer() }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(LyricsService.cleanTitle(track.title)).font(.system(size: 16, weight: .bold)).lineLimit(1).help(track.title)
                                .contentTransition(.opacity)
                            Text(track.artist).font(.system(size: 12.5)).foregroundStyle(.primary.opacity(0.6)).lineLimit(1)
                            HStack(spacing: 5) {
                                Text(m.music.playerName).foregroundStyle(.primary.opacity(0.5))
                                Text(m.music.playing ? "Playing" : "Paused").foregroundStyle(m.accent(prefs)).fontWeight(.semibold)
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ColumnRule().frame(height: 56)
                    Controls().frame(width: 150)
                }
                Scrubber(track: track)
                if prefs.showLyrics && !m.lyrics.lines.isEmpty { LyricLine() }
            }
            .id(track.key)
            .transition(.blurReplace)
        } else {
            HStack(spacing: 22) {
                Artwork(image: nil, size: 92, corner: 18)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Nothing playing").font(.system(size: 17, weight: .bold))
                    Button("Open Music") { m.music.openPlayer() }.buttonStyle(Chip())
                }
            }
        }
    }
}

struct Scrubber: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var track: Track
    @Local private var dragging: Double?
    @Local private var hover = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !m.music.playing)) { ctx in
            let pos = dragging ?? m.music.position(at: ctx.date)
            let frac = track.duration > 0 ? pos / track.duration : 0
            HStack(spacing: 10) {
                Text(clock(pos)).frame(width: 36, alignment: .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.14))
                        Capsule().fill(m.accent(prefs).gradient).frame(width: max(4, g.size.width * frac))
                    }
                    .frame(height: hover || dragging != nil ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in dragging = max(0, min(1, v.location.x / g.size.width)) * track.duration }
                        .onEnded { _ in if let d = dragging { m.music.seek(d) }; dragging = nil })
                }
                .frame(height: 12)
                Text("-" + clock(max(0, track.duration - pos))).frame(width: 40, alignment: .trailing)
            }
            .font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(.primary.opacity(0.6))
        }
        .onHover { h in withAnimation(.snappy(duration: 0.2)) { hover = h } }
    }
}

struct Controls: View {
    @Environment(NotchModel.self) private var m
    var body: some View {
        HStack(spacing: 18) {
            Spacer(minLength: 0)
            button("backward.fill", 15) { m.music.previous() }
            button(m.music.playing ? "pause.fill" : "play.fill", 24) { m.music.playPause() }
                .contentTransition(.symbolEffect(.replace.downUp))
            button("forward.fill", 15) { m.music.next() }
            Spacer(minLength: 0)
        }
    }
    private func button(_ icon: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold)).frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(Pressable())
    }
}

/// The line being sung, lit in the accent colour; the next one waits below, dimmed. Lines slide up as the song moves on.
struct LyricLine: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 10, paused: !m.music.playing)) { ctx in
            let lines = m.lyrics.lines
            let i = m.lyrics.index(at: m.music.position(at: ctx.date))
            let current = i.map { lines[$0].text } ?? ""
            VStack(alignment: .leading, spacing: 2) {
                if lines.isEmpty {
                    Text(" ").font(.system(size: 14))
                } else {
                    Text(current.isEmpty ? "♪" : current)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(m.accent(prefs))
                        .id("c\(i ?? -1)")
                        .transition(.asymmetric(insertion: .push(from: .bottom), removal: .push(from: .bottom)).combined(with: .opacity))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: i)
        }
    }
}

struct WeatherCard: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        if prefs.city.isEmpty {
            Button { AppDelegate.shared.showSettings(tab: "weather") } label: {
                Label("Add your city for weather", systemImage: "cloud.sun.fill").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(Chip())
        } else if let t = m.weather.temp {
            HStack(spacing: 10) {
                Image(systemName: m.weather.symbol).symbolRenderingMode(prefs.style.isLight ? .hierarchical : .multicolor).font(.system(size: 26))
                    .symbolEffect(.pulse, options: .nonRepeating, value: m.weather.code)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Int(t.rounded()))°").font(.system(size: 22, weight: .semibold).monospacedDigit())
                    Text(m.weather.summary).font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.6)).lineLimit(1)
                        .help("\(prefs.city)" + (m.weather.high.map { ", high \(Int($0.rounded()))°" } ?? "") + (m.weather.low.map { ", low \(Int($0.rounded()))°" } ?? ""))
                }
            }
        }
    }
}

/// Today: the weather, big, and what's next on your calendar (or the month).
struct DayView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    @Local private var month = false

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            WeatherHero().frame(width: 190, alignment: .leading).frame(maxHeight: .infinity)
            ColumnRule()
            Group {
                if month { MonthView(close: { withAnimation(.snappy) { month = false } }).transition(.blurReplace) }
                else { UpNext(showMonth: { withAnimation(.snappy) { month = true } }) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(.snappy, value: month)
    }
}

struct WeatherHero: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        if prefs.city.isEmpty {
            Button { AppDelegate.shared.showSettings(tab: "weather") } label: { Label("Add your city", systemImage: "cloud.sun.fill") }
                .buttonStyle(Chip())
        } else if let t = m.weather.temp {
            HStack(spacing: 14) {
                Image(systemName: m.weather.symbol).symbolRenderingMode(prefs.style.isLight ? .hierarchical : .multicolor).font(.system(size: 44))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(t.rounded()))°").font(.system(size: 46, weight: .bold).monospacedDigit())
                    Text(m.weather.summary).font(.system(size: 13, weight: .medium)).foregroundStyle(.primary.opacity(0.7))
                    if let h = m.weather.high, let l = m.weather.low {
                        Text("\(prefs.city) · \(Int(h.rounded()))° / \(Int(l.rounded()))°").font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(.primary.opacity(0.55)).lineLimit(1)
                    }
                }
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

/// Weather and Up next, or the month at a glance (click "Month").
struct RightColumn: View {
    @Environment(NotchModel.self) private var m
    @Local private var month = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if month { MonthView(close: { withAnimation(.snappy) { month = false } }).transition(.blurReplace) }
            else {
                WeatherCard()
                UpNext(showMonth: m.calendar.allowed ? { withAnimation(.snappy) { month = true } } : nil)
            }
        }
        .animation(.snappy, value: month)
    }
}

struct MonthView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var close: () -> Void
    private let cal = Calendar.current

    var body: some View {
        let start = m.calendar.month.start
        let days = cal.range(of: .day, in: .month, for: start)!.count
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let today = cal.isDate(start, equalTo: Date(), toGranularity: .month) ? cal.component(.day, from: Date()) : -1
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text(start, format: .dateTime.month(.wide).year()).font(.system(size: 12, weight: .semibold))
                Spacer()
                Group {
                    Button { m.calendar.showMonth(-1) } label: { Image(systemName: "chevron.left") }
                    Button { m.calendar.showMonth(1) } label: { Image(systemName: "chevron.right") }
                    Button { m.calendar.showMonth(0); close() } label: { Image(systemName: "xmark") }
                }
                .font(.system(size: 10, weight: .bold)).foregroundStyle(.primary.opacity(0.6)).buttonStyle(Pressable())
            }
            let cols = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
            LazyVGrid(columns: cols, spacing: 1) {
                ForEach(0..<7, id: \.self) { i in
                    Text(cal.veryShortWeekdaySymbols[(i + cal.firstWeekday - 1) % 7]).font(.system(size: 9, weight: .semibold)).foregroundStyle(.primary.opacity(0.55))
                }
                ForEach(0..<(lead + days), id: \.self) { i in
                    let d = i - lead + 1
                    if d < 1 { Color.clear.frame(height: 15) }
                    else {
                        Text("\(d)").font(.system(size: 10, weight: d == today ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(d == today ? Color.black : Color.primary.opacity(0.85))
                            .frame(width: 18, height: 15)
                            .background { if d == today { Capsule().fill(m.accent(prefs)) } }
                            .overlay(alignment: .bottom) {
                                if m.calendar.busyDays.contains(d) && d != today { Circle().fill(m.accent(prefs)).frame(width: 3, height: 3).offset(y: 2.5) }
                            }
                    }
                }
            }
        }
        .onTapGesture(count: 2) { m.calendar.openCalendar() }
    }
}

struct UpNext: View {
    @Environment(NotchModel.self) private var m
    var showMonth: (() -> Void)?

    var body: some View {
        if !m.calendar.allowed {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your calendar isn't connected").font(.system(size: 12.5)).foregroundStyle(.primary.opacity(0.6))
                Button("Connect") { m.calendar.request() }.buttonStyle(Chip())
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                if m.calendar.events.isEmpty {
                    Text("Nothing this week").font(.system(size: 12)).foregroundStyle(.primary.opacity(0.62))
                        .onTapGesture { showMonth?() }
                }
                ForEach(m.calendar.events.prefix(3)) { e in
                    HStack(spacing: 8) {
                        Capsule().fill(e.color).frame(width: 3, height: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                            Text(when(e)).font(.system(size: 11).monospacedDigit()).foregroundStyle(.primary.opacity(0.62))
                        }
                        Spacer(minLength: 4)
                        if let link = e.link {
                            Button { NSWorkspace.shared.open(link) } label: { Label("Join", systemImage: "video.fill") }
                                .buttonStyle(Chip()).help(link.host ?? "Join the call")
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showMonth?() }
                    .help("Show the month")
                }
            }
        }
    }

    private func when(_ e: CalendarService.Event) -> String {
        let now = Date()
        if e.allDay { return Calendar.current.isDateInToday(e.start) ? "All day" : e.start.formatted(.dateTime.weekday(.wide)) }
        if e.start <= now { return "Now · until " + e.end.formatted(date: .omitted, time: .shortened) }
        let mins = Int(e.start.timeIntervalSince(now) / 60)
        if mins < 60 { return "In \(max(1, mins)) min" }
        if Calendar.current.isDateInToday(e.start) { return e.start.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInTomorrow(e.start) { return "Tomorrow " + e.start.formatted(date: .omitted, time: .shortened) }
        return e.start.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}

/// A small rounded button for secondary actions.
struct Chip: ButtonStyle {
    var compact = false
    /// A filled, coloured chip for the page's main action.
    var fill: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        if let fill { MainChip(label: configuration.label, fill: fill, pressed: configuration.isPressed) }
        else {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, compact ? 8 : 11).padding(.vertical, 6)
                .background(Capsule().fill(.primary.opacity(configuration.isPressed ? 0.2 : 0.1)))
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
        }
    }
}

/// The page's one main button: a clean, solid capsule that brightens on hover and presses in when clicked.
struct MainChip<L: View>: View {
    var label: L
    var fill: Color
    var pressed: Bool
    @Local private var hover = false

    var body: some View {
        label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 7)
            // A touch deeper than the accent so white text stays crisp.
            .background(Capsule().fill(Color(nsColor: NSColor(fill).blended(withFraction: 0.2, of: .black) ?? NSColor(fill)))
                .brightness(pressed ? -0.08 : hover ? 0.06 : 0))
            .scaleEffect(pressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: pressed)
            .animation(.easeOut(duration: 0.15), value: hover)
            .onHover { hover = $0 }
    }
}
