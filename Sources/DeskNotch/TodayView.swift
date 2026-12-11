import SwiftUI

/// The next prayer, large, with a countdown; on the right the day drawn as the sun's path, with each prayer on it
/// and a glowing marker for now.
struct PrayerView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        if !prefs.prayers {
            VStack(alignment: .leading, spacing: 10) {
                Text("Prayer times are off").font(.system(size: 13)).foregroundStyle(.primary.opacity(0.62))
                Button("Turn on") { prefs.prayers = true; m.prayer.refresh() }.buttonStyle(Chip())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if prefs.city.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Prayer times need your city").font(.system(size: 13)).foregroundStyle(.primary.opacity(0.62))
                Button("Add your city") { AppDelegate.shared.showSettings(tab: "weather") }.buttonStyle(Chip())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if m.prayer.today.isEmpty {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                HStack(alignment: .top, spacing: 28) {
                    hero(ctx.date).frame(width: 190, alignment: .leading)
                    SunPath(times: m.prayer.today, now: ctx.date, next: m.prayer.next(after: ctx.date), accent: m.accent(prefs))
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    @ViewBuilder private func hero(_ now: Date) -> some View {
        if let n = m.prayer.next(after: now) {
            let prev = m.prayer.times.last { $0.date <= now && $0.name != "Sunrise" }?.date ?? Calendar.current.startOfDay(for: now)
            let frac = min(1, max(0, now.timeIntervalSince(prev) / n.date.timeIntervalSince(prev)))
            VStack(alignment: .leading, spacing: 4) {
                Text("Next").font(.system(size: 12, weight: .medium)).foregroundStyle(.primary.opacity(0.55))
                Text(n.name).font(.system(size: 30, weight: .bold))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(n.date, format: .dateTime.hour().minute()).font(.system(size: 15, weight: .semibold).monospacedDigit())
                    Text(countdown(n.date.timeIntervalSince(now))).font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(m.accent(prefs)).contentTransition(.numericText(countsDown: true))
                }
                GeometryReader { g in
                    Capsule().fill(.primary.opacity(0.12))
                        .overlay(alignment: .leading) { Capsule().fill(m.accent(prefs).gradient).frame(width: max(4, g.size.width * frac)) }
                }
                .frame(height: 4).padding(.top, 6)
            }
        }
    }

    private func countdown(_ s: Double) -> String {
        let mins = Int(s / 60), h = mins / 60
        return h > 0 ? "in \(h)h \(mins % 60)m" : (mins > 0 ? "in \(mins) min" : "now")
    }
}

/// From the first prayer to the last as an arc, like the sun crossing the sky. Labels sit evenly below so they
/// never collide, even when Maghrib and Isha are close together.
struct SunPath: View {
    var times: [PrayerService.Time]
    var now: Date
    var next: PrayerService.Time?
    var accent: Color

    private var prayers: [PrayerService.Time] { times.filter { $0.name != "Sunrise" } }

    var body: some View {
        VStack(spacing: 8) {
            Canvas { ctx, size in
                guard let first = prayers.first?.date, let last = prayers.last?.date, last > first else { return }
                let span = last.timeIntervalSince(first)
                let base = size.height - 4, top: CGFloat = 8
                func point(_ d: Date) -> CGPoint {
                    let t = min(1, max(0, d.timeIntervalSince(first) / span))
                    return CGPoint(x: 6 + (size.width - 12) * t, y: base - (base - top) * sin(.pi * t))
                }
                var arc = Path(), done = Path()
                for i in 0...60 {
                    let d = first.addingTimeInterval(span * Double(i) / 60)
                    i == 0 ? arc.move(to: point(d)) : arc.addLine(to: point(d))
                    if d <= now { i == 0 ? done.move(to: point(d)) : done.addLine(to: point(d)) }
                }
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: base)); $0.addLine(to: CGPoint(x: size.width, y: base)) },
                           with: .color(.primary.opacity(0.1)), lineWidth: 1)
                ctx.stroke(arc, with: .color(.primary.opacity(0.18)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                ctx.stroke(done, with: .color(accent.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                for p in prayers {
                    let c = point(p.date), big = p.id == next?.id
                    let r: CGFloat = big ? 4.5 : 3
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                             with: .color(p.date <= now ? accent : .primary.opacity(big ? 0.9 : 0.35)))
                }
                if now > first && now < last {
                    let c = point(now)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28)), with: .color(accent.opacity(0.18)))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)), with: .color(.white))
                }
            }
            .frame(height: 56)
            HStack(spacing: 0) {
                ForEach(prayers) { p in
                    let isNext = p.id == next?.id
                    VStack(spacing: 1) {
                        Text(p.name).font(.system(size: 11, weight: isNext ? .bold : .medium))
                        Text(p.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).font(.system(size: 11).monospacedDigit())
                    }
                    .foregroundStyle(isNext ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(p.date <= now ? 0.45 : 0.75)))
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Today's water: the count, large, and a ring that fills as you drink. Click the ring to add a glass.
struct WaterView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    private let blue = Color(red: 0.35, green: 0.72, blue: 1)

    var body: some View {
        let goal = max(1, prefs.waterGoal)
        let frac = min(1, Double(m.water.count) / Double(goal))
        HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(m.water.count)").font(.system(size: 40, weight: .bold).monospacedDigit()).contentTransition(.numericText())
                    Text("of \(goal) glasses").font(.system(size: 14, weight: .medium)).foregroundStyle(.primary.opacity(0.6))
                }
                Text(m.water.count >= goal ? "Goal reached today" : prefs.waterEvery > 0 ? "Reminder every \(prefs.waterEvery) min" : "Today")
                    .font(.system(size: 12)).foregroundStyle(.primary.opacity(0.55))
                HStack(spacing: 8) {
                    Button { m.water.add() } label: { Label("Drink", systemImage: "drop.fill") }.buttonStyle(Chip(fill: blue))
                    Button { m.water.add(-1) } label: { Image(systemName: "minus") }.buttonStyle(Chip()).disabled(m.water.count == 0)
                        .help("Undo a glass")
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Circle().stroke(.primary.opacity(0.1), lineWidth: 8)
                Circle().trim(from: 0, to: frac).stroke(blue.gradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Image(systemName: "drop.fill").font(.system(size: 14)).foregroundStyle(blue).symbolEffect(.bounce, value: m.water.count)
                    Text("\(Int(frac * 100))%").font(.system(size: 15, weight: .bold).monospacedDigit()).contentTransition(.numericText())
                }
            }
            .frame(width: 92, height: 92)
            .contentShape(Circle())
            .onTapGesture { m.water.add() }
            .help("Click to add a glass")
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: m.water.count)
        }
    }
}
