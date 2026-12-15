import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

// MARK: Shelf

struct ShelfView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs

    var body: some View {
        if m.shelf.items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: m.dropTargeted ? "tray.and.arrow.down.fill" : "tray.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(m.dropTargeted ? m.accent(prefs) : .primary.opacity(0.5))
                    .symbolEffect(.bounce, value: m.dropTargeted)
                Text(m.dropTargeted ? "Let go to keep it here" : "Drag files onto the notch to hold them here")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary.opacity(0.6))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.primary.opacity(m.dropTargeted ? 0.4 : 0.14), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(m.shelf.items.count) item\(m.shelf.items.count == 1 ? "" : "s") · drag out to use")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.primary.opacity(0.62))
                    Spacer()
                    Button { m.shelf.airDrop(m.shelf.items) } label: { Label("AirDrop all", systemImage: "airplayaudio") }.buttonStyle(Chip())
                    Button("Clear") { m.shelf.clear() }.buttonStyle(Chip())
                }
                // One row that scrolls sideways: fits the page's height, with room above for the remove badge.
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(m.shelf.items, id: \.self) { ShelfTile(url: $0) }
                    }
                    .padding(.top, 7).padding(.horizontal, 4).padding(.bottom, 4)
                }
                .scrollIndicators(.never)
            }
        }
    }
}

struct ShelfTile: View {
    @Environment(NotchModel.self) private var m
    var url: URL
    @Local private var hover = false
    /// A Quick Look preview (the picture itself for images); the file's icon until it arrives.
    @Local private var thumb: NSImage?

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: thumb ?? NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: thumb == nil ? 0 : 5, style: .continuous))
                .frame(width: 62, height: 40)
                .shadow(color: .black.opacity(0.4), radius: 5, y: 2)
            Text(url.lastPathComponent).font(.system(size: 10.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                .frame(width: 84)
                .help(url.lastPathComponent)
        }
        .padding(.horizontal, 8).padding(.vertical, 9)
        .background(.primary.opacity(hover ? 0.1 : 0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { m.shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(.primary.opacity(0.7))
                }
                .buttonStyle(Pressable()).offset(x: 4, y: -4).transition(.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(hover ? 1.04 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hover)
        .onHover { hover = $0 }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .task(id: url) {
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 124, height: 80), scale: 2, representationTypes: .thumbnail)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { thumb = rep.nsImage }
        }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("AirDrop") { m.shelf.airDrop([url]) }
            Divider()
            Button("Remove from Shelf") { m.shelf.remove(url) }
        }
        .transition(.scale(scale: 0.5).combined(with: .opacity))
    }
}

// MARK: Clipboard

struct ClipboardView: View {
    @Environment(NotchModel.self) private var m
    @Local private var query = ""

    private var shown: [Clip] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = q.isEmpty ? m.clipboard.clips : m.clipboard.clips.filter { $0.text?.localizedCaseInsensitiveContains(q) == true }
        return list.filter(\.pinned) + list.filter { !$0.pinned }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.primary.opacity(0.6))
                TextField("Search what you copied", text: $query).textFieldStyle(.plain).font(.system(size: 13))
                Button { AppDelegate.shared.controller.grabText() } label: { Image(systemName: "text.viewfinder") }
                    .buttonStyle(Pressable()).foregroundStyle(.primary.opacity(0.6)).help("Copy text from the screen (⌃⌥O)")
                if !m.clipboard.clips.isEmpty {
                    Button { m.clipboard.clear() } label: { Image(systemName: "trash") }
                        .buttonStyle(Pressable()).foregroundStyle(.primary.opacity(0.6)).help("Clear all")
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            if shown.isEmpty {
                Text(m.clipboard.clips.isEmpty ? "Things you copy show up here." : "Nothing matches.")
                    .font(.system(size: 12)).foregroundStyle(.primary.opacity(0.62)).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(shown) { ClipRow(clip: $0) }
                    }
                }
                .scrollIndicators(.never)
                // Rows fade out at the bottom instead of being cut, hinting there's more to scroll.
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
        }
    }
}

struct ClipRow: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var clip: Clip
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            if let img = m.clipboard.image(clip) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 34, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text("Image").font(.system(size: 12.5)).foregroundStyle(.primary.opacity(0.8))
            } else {
                Text((clip.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ⏎ "))
                    .font(.system(size: 12.5)).lineLimit(1).foregroundStyle(.primary.opacity(0.9))
            }
            Spacer(minLength: 8)
            if hover {
                Button { m.clipboard.togglePin(clip) } label: { Image(systemName: clip.pinned ? "pin.slash.fill" : "pin.fill") }
                    .buttonStyle(Pressable()).transition(.opacity)
                Button { m.clipboard.remove(clip) } label: { Image(systemName: "trash") }
                    .buttonStyle(Pressable()).transition(.opacity)
            } else {
                if clip.pinned { Image(systemName: "pin.fill").foregroundStyle(m.accent(prefs)) }
                Text(clip.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.primary.opacity(0.58))
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.primary.opacity(0.7))
        .padding(.horizontal, 10).frame(height: 32)
        .background(.primary.opacity(hover ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        .onTapGesture { m.clipboard.copy(clip); m.flash("Copied") }
        .help(clip.app.map { "Copied from \($0). Click to copy again." } ?? "Click to copy again.")
    }
}

// MARK: Ask

struct AskView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var close: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var ask = m.ask
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if ask.messages.isEmpty { hints }
                        ForEach(ask.messages) { msg in bubble(msg).id(msg.id) }
                        if let e = ask.error {
                            Label(e, systemImage: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(.orange)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.never)
                .onChange(of: ask.messages.last?.text) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }

            HStack(spacing: 8) {
                Picker("", selection: $ask.mode) { ForEach(AskService.Mode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 150)
                HStack(spacing: 6) {
                    TextField(ask.mode == .ask ? "Ask anything, or type 12*7, 100 usd to pkr" : "Text to translate into \(prefs.translateTo)", text: $ask.input)
                        .textFieldStyle(.plain).font(.system(size: 13.5))
                        .focused($focused)
                        .onSubmit { ask.submit() }
                    if let instant = ask.instant {
                        Text(instant).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(m.accent(prefs))
                            .lineLimit(1).transition(.scale(scale: 0.8, anchor: .trailing).combined(with: .opacity))
                    }
                    if ask.streaming {
                        Button { ask.stop() } label: { Image(systemName: "stop.circle.fill").font(.system(size: 16)) }.buttonStyle(Pressable())
                    } else if !ask.messages.isEmpty {
                        Button { ask.clear() } label: { Image(systemName: "arrow.counterclockwise").font(.system(size: 12, weight: .bold)) }
                            .buttonStyle(Pressable()).help("New conversation")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(m.accent(prefs).opacity(focused ? 0.6 : 0), lineWidth: 1))
                .animation(.snappy(duration: 0.2), value: ask.instant)
                .animation(.easeOut(duration: 0.15), value: focused)
            }
        }
        .onAppear { if m.focusAsk > 0 { focused = true } }
        .onChange(of: m.focusAsk) { _, _ in focused = true }
        .onExitCommand { close() }
    }

    private var hints: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ask \(prefs.provider.title) anything, translate, or do a quick sum").font(.system(size: 13, weight: .semibold))
            Text("⌃⌥Space from any app").font(.system(size: 12)).foregroundStyle(.primary.opacity(0.55))
            if !m.ask.hasKey {
                Button("Add your \(prefs.provider.title) key") { AppDelegate.shared.showSettings(tab: "ai") }.buttonStyle(Chip())
            }
        }
    }

    @ViewBuilder private func bubble(_ msg: AskService.Message) -> some View {
        if msg.fromUser {
            Text(msg.text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary.opacity(0.75))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(m.accent(prefs).opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            HStack(alignment: .top, spacing: 6) {
                if msg.text.isEmpty { TypingDots(color: m.accent(prefs)) }
                else {
                    Text(markdown(msg.text)).font(.system(size: 13.5)).textSelection(.enabled).lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !m.ask.streaming || msg.id != m.ask.messages.last?.id {
                        Button {
                            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(msg.text, forType: .string)
                            m.flash("Copied")
                        } label: { Image(systemName: "doc.on.doc").font(.system(size: 11)) }
                        .buttonStyle(Pressable()).foregroundStyle(.primary.opacity(0.62)).help("Copy")
                    }
                }
            }
            .transition(.opacity)
        }
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

struct TypingDots: View {
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(color).frame(width: 6, height: 6)
                        .opacity(0.35 + 0.65 * max(0, sin(t * 6 - Double(i) * 0.8)))
                        .offset(y: -2.5 * max(0, sin(t * 6 - Double(i) * 0.8)))
                }
            }
            .frame(height: 16)
        }
    }
}

// MARK: Focus

struct FocusView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    @Local private var newTodo = ""

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                modes
                hero
                status
                below
            }
            .frame(width: 230, alignment: .leading)
            ColumnRule()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) { controls }
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(m.accent(prefs))
                    TextField("Add a to-do, like Call Ali at 5pm", text: $newTodo).textFieldStyle(.plain).font(.system(size: 13))
                        .onSubmit { m.focus.add(newTodo); newTodo = "" }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(m.focus.todos) { TodoRow(todo: $0) }
                        reminders
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .onAppear { m.reminders.refresh() }
    }

    /// The time, large: what's left on the focus timer or countdown, or the stopwatch.
    private var hero: some View {
        let running = m.clockMode == 0 ? m.focus.running : m.clockMode == 1 ? m.clocks.timerRunning : m.clocks.stopwatchRunning
        return TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let v: Double = switch m.clockMode {
            case 1: m.clocks.timerSet ? m.clocks.timerLeft(at: ctx.date) : 0
            case 2: m.clocks.elapsed(at: ctx.date).rounded(.down)
            default: m.focus.remaining(at: ctx.date)
            }
            Text(clock(v)).font(.system(size: 40, weight: .bold).monospacedDigit())
                .foregroundStyle(running ? AnyShapeStyle(.primary) : AnyShapeStyle(.primary.opacity(0.85)))
                .contentTransition(.numericText(countsDown: m.clockMode != 2))
                .animation(.snappy, value: Int(v))
        }
    }

    /// One line of context under the time: which round, and whether it's running.
    @ViewBuilder private var status: some View {
        let accent = m.accent(prefs)
        Group {
            switch m.clockMode {
            case 0:
                HStack(spacing: 6) {
                    Text(m.focus.phase == .focus ? "Round \(m.focus.sessionsToday % 4 + 1) of 4" : "Break").foregroundStyle(.primary.opacity(0.6))
                    Text(m.focus.running ? (m.focus.phase == .focus ? "Focusing" : "Resting") : m.focus.paused != nil ? "Paused" : "Ready")
                        .foregroundStyle(accent).fontWeight(.semibold)
                }
            case 1:
                Text(m.clocks.timerSet ? (m.clocks.timerRunning ? "Counting down" : "Paused") : "Pick a length")
                    .foregroundStyle(m.clocks.timerRunning ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.6)))
            default:
                Text(m.clocks.stopwatchRunning ? "Running" : "Stopped")
                    .foregroundStyle(m.clocks.stopwatchRunning ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.6)))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .contentTransition(.opacity)
    }

    /// Under the time: today's four focus rounds, or quick countdown lengths.
    @ViewBuilder private var below: some View {
        switch m.clockMode {
        case 0:
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { i in
                    let done = i < m.focus.sessionsToday % 4 || (m.focus.sessionsToday > 0 && m.focus.sessionsToday % 4 == 0)
                    let now = i == m.focus.sessionsToday % 4 && m.focus.running && m.focus.phase == .focus
                    Capsule().fill(done ? AnyShapeStyle(m.accent(prefs).gradient) : AnyShapeStyle(.primary.opacity(now ? 0.35 : 0.12)))
                        .frame(height: 5)
                }
            }
            .frame(width: 150)
            .padding(.top, 4)
            .help("\(m.focus.sessionsToday) focus rounds today")
        case 1 where !m.clocks.timerSet:
            HStack(spacing: 5) {
                ForEach([1, 5, 10, 30], id: \.self) { n in
                    Button("\(n)m") { m.clocks.startTimer(minutes: Double(n)) }.buttonStyle(Chip(compact: true))
                }
            }
        default:
            EmptyView()
        }
    }

    private var modes: some View {
        HStack(spacing: 2) {
            ForEach(Array(["Focus", "Timer", "Stopwatch"].enumerated()), id: \.offset) { i, name in
                Button { withAnimation(.snappy) { m.clockMode = i } } label: {
                    Text(name).font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(m.clockMode == i ? Color.primary : Color.primary.opacity(0.45))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background { if m.clockMode == i { Capsule().fill(.primary.opacity(0.1)) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var controls: some View {
        switch m.clockMode {
        case 1:
            if m.clocks.timerSet {
                Button(m.clocks.timerRunning ? "Pause" : "Resume") { m.clocks.toggleTimer() }.buttonStyle(Chip(fill: m.accent(prefs)))
                Button { m.clocks.cancelTimer() } label: { Image(systemName: "xmark") }.buttonStyle(Chip()).help("Cancel")
            }
        case 2:
            Button(m.clocks.stopwatchRunning ? "Pause" : "Start") { m.clocks.toggleStopwatch() }.buttonStyle(Chip(fill: m.accent(prefs)))
            Button { m.clocks.resetStopwatch() } label: { Image(systemName: "arrow.counterclockwise") }.buttonStyle(Chip()).help("Reset")
        default:
            Button(m.focus.running ? "Pause" : "Start \(m.focus.phase == .focus ? "focus" : "break")") { m.focus.startPause() }
                .buttonStyle(Chip(fill: m.accent(prefs)))
            Button { m.focus.reset() } label: { Image(systemName: "arrow.counterclockwise") }.buttonStyle(Chip()).help("Reset")
            Button { m.focus.skip() } label: { Image(systemName: "forward.end.fill") }.buttonStyle(Chip()).help("Skip to \(m.focus.phase == .focus ? "break" : "focus")")
        }
    }

    @ViewBuilder private var reminders: some View {
        if m.reminders.allowed {
            if !m.reminders.items.isEmpty {
                Text("Reminders").font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary.opacity(0.58)).padding(.top, 6).padding(.leading, 6)
                ForEach(m.reminders.items) { r in
                    HStack(spacing: 9) {
                        Button { m.reminders.complete(r) } label: { Image(systemName: "circle").font(.system(size: 15)).foregroundStyle(r.color) }
                            .buttonStyle(Pressable())
                        Text(r.title).font(.system(size: 12.5)).lineLimit(1)
                        Spacer()
                        if let due = r.due, !Calendar.current.isDate(due, equalTo: Calendar.current.startOfDay(for: due), toGranularity: .minute) {
                            Text(due, format: .dateTime.hour().minute()).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.primary.opacity(0.58))
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 4)
                }
            }
        }
    }
}

struct TodoRow: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var todo: Todo
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 9) {
            Button { m.focus.toggle(todo) } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15)).foregroundStyle(todo.done ? m.accent(prefs) : .primary.opacity(0.58))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(Pressable())
            Text(todo.text).font(.system(size: 12.5)).strikethrough(todo.done, color: .primary.opacity(0.58))
                .foregroundStyle(.primary.opacity(todo.done ? 0.4 : 0.9)).lineLimit(1)
            Spacer()
            if let due = todo.due, !todo.done, !hover {
                Text(due, format: Calendar.current.isDateInToday(due) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(due < Date() ? AnyShapeStyle(m.accent(prefs)) : AnyShapeStyle(.primary.opacity(0.58)))
            }
            if hover {
                Button { m.focus.remove(todo) } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(Pressable()).foregroundStyle(.primary.opacity(0.62))
            }
        }
        .padding(.horizontal, 6).frame(height: 28)
        .background(.primary.opacity(hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { hover = $0 }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
