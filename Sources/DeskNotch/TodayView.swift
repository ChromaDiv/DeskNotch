import SwiftUI

/// Prayer times with the next one counting down, and today's water.
struct TodayView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            prayers
            if prefs.prayers { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1) }
            water
        }
    }

    @ViewBuilder private var prayers: some View {
        if !prefs.prayers {
            EmptyView()
        } else if prefs.city.isEmpty {
            HStack {
                Label("Prayer times need your city", systemImage: "moon.stars.fill").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary.opacity(0.6))
                Spacer()
                Button("Add your city") { AppDelegate.shared.showSettings(tab: "weather") }.buttonStyle(Chip())
            }
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let next = m.prayer.next(after: ctx.date)
                HStack(spacing: 6) {
                    ForEach(m.prayer.today) { p in
                        let isNext = p.id == next?.id
                        let past = p.date < ctx.date
                        VStack(spacing: 3) {
                            Text(p.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(isNext ? m.accent(prefs) : .primary.opacity(past ? 0.35 : 0.6))
                            Text(p.date, format: .dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute())
                                .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.primary.opacity(past && !isNext ? 0.4 : 0.95))
                            Text(isNext ? countdown(p.date.timeIntervalSince(ctx.date)) : " ")
                                .font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundStyle(m.accent(prefs))
                                .contentTransition(.numericText(countsDown: true))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isNext {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(m.accent(prefs).opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(m.accent(prefs).opacity(0.35), lineWidth: 1))
                            }
                        }
                    }
                }
                .animation(.snappy, value: next?.id)
                .overlay {
                    if m.prayer.today.isEmpty { ProgressView().controlSize(.small) }
                }
            }
        }
    }

    private var water: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill").font(.system(size: 18)).foregroundStyle(Color(red: 0.35, green: 0.72, blue: 1))
                .symbolEffect(.bounce, value: m.water.count)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(m.water.count) of \(prefs.waterGoal) glasses").font(.system(size: 13, weight: .semibold)).contentTransition(.numericText())
                Text(prefs.waterEvery > 0 ? "Reminder every \(prefs.waterEvery) min" : "Reminders off · Settings")
                    .font(.system(size: 11)).foregroundStyle(.primary.opacity(0.6))
            }
            Spacer(minLength: 6)
            HStack(spacing: 3) {
                ForEach(0..<max(prefs.waterGoal, m.water.count), id: \.self) { i in
                    Capsule()
                        .fill(i < m.water.count ? AnyShapeStyle(Color(red: 0.35, green: 0.72, blue: 1).gradient) : AnyShapeStyle(.primary.opacity(0.1)))
                        .frame(width: 9, height: 24)
                        .scaleEffect(y: i < m.water.count ? 1 : 0.8, anchor: .bottom)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: m.water.count)
            Button { m.water.add(-1) } label: { Image(systemName: "minus") }.buttonStyle(Chip()).disabled(m.water.count == 0)
            Button { m.water.add() } label: { Label("Glass", systemImage: "plus") }.buttonStyle(Chip())
        }
    }

    private func countdown(_ s: Double) -> String {
        let m = Int(s / 60), h = m / 60
        return h > 0 ? "in \(h)h \(m % 60)m" : (m > 0 ? "in \(m) min" : "now")
    }
}
