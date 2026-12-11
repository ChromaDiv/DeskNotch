import SwiftUI
import AVFoundation

/// System use at a glance, and your Shortcuts one click away.
struct ToolsView: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    @Local private var filter = ""

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 11) {
                Meter(icon: "cpu", label: "CPU", value: m.stats.cpu, text: "\(Int((m.stats.cpu * 100).rounded()))%")
                Meter(icon: "memorychip", label: "Memory", value: m.stats.memory, text: String(format: "%.1f GB", m.stats.memoryUsedGB))
                HStack(spacing: 14) {
                    Label(StatsService.rate(m.stats.down), systemImage: "arrow.down").help("Download speed")
                    Label(StatsService.rate(m.stats.up), systemImage: "arrow.up").help("Upload speed")
                }
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.primary.opacity(0.7))
                .contentTransition(.numericText())
            }
            .frame(width: 240, alignment: .leading)
            .animation(.snappy, value: m.stats.cpu)
            Rectangle().fill(.primary.opacity(0.08)).frame(width: 1)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Image(systemName: "square.2.layers.3d.fill").foregroundStyle(m.accent(prefs))
                    TextField("Find a shortcut", text: $filter).textFieldStyle(.plain).font(.system(size: 12.5))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                let list = filter.isEmpty ? m.shortcuts.names : m.shortcuts.names.filter { $0.localizedCaseInsensitiveContains(filter) }
                if m.shortcuts.names.isEmpty {
                    Text("Shortcuts you make in the Shortcuts app show up here.").font(.system(size: 12)).foregroundStyle(.primary.opacity(0.62))
                        .padding(.top, 4)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(list, id: \.self) { name in ShortcutRow(name: name) }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
        .onAppear { m.stats.start(); m.shortcuts.load() }
        .onDisappear { m.stats.stop() }
    }
}

struct Meter: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var icon: String, label: String, value: Double, text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label(label, systemImage: icon).font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(text).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.primary.opacity(0.7))
                    .contentTransition(.numericText())
            }
            GeometryReader { g in
                Capsule().fill(.primary.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill((value > 0.85 ? Color.red : m.accent(prefs)).gradient).frame(width: max(6, g.size.width * min(1, value)))
                    }
            }
            .frame(height: 6)
        }
    }
}

struct ShortcutRow: View {
    @Environment(NotchModel.self) private var m
    @Environment(Prefs.self) private var prefs
    var name: String
    @Local private var hover = false

    var body: some View {
        Button {
            m.shortcuts.run(name) { ok in m.flash(ok ? name : "\(name) didn't finish", icon: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill", for: 2) }
        } label: {
            HStack(spacing: 8) {
                if m.shortcuts.running == name { ProgressView().controlSize(.mini).frame(width: 14) }
                else { Image(systemName: "play.fill").font(.system(size: 9)).foregroundStyle(m.accent(prefs)).frame(width: 14) }
                Text(name).font(.system(size: 12.5)).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.primary.opacity(hover ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .disabled(m.shortcuts.running != nil)
    }
}

/// A camera preview to check yourself before a call. The camera runs only while this page is open.
struct MirrorView: View {
    @Local private var status = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        Group {
            switch status {
            case .authorized:
                CameraPreview().clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 1))
                    .aspectRatio(16 / 9, contentMode: .fit)
            case .notDetermined:
                VStack(spacing: 10) {
                    Image(systemName: "web.camera.fill").font(.system(size: 26)).foregroundStyle(.primary.opacity(0.62))
                    Button("Turn on the camera") {
                        AVCaptureDevice.requestAccess(for: .video) { _ in
                            DispatchQueue.main.async { status = AVCaptureDevice.authorizationStatus(for: .video) }
                        }
                    }
                    .buttonStyle(Chip())
                }
            default:
                VStack(spacing: 10) {
                    Text("DeskNotch isn't allowed to use the camera.").font(.system(size: 12.5)).foregroundStyle(.primary.opacity(0.6))
                    Button("Open Camera settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                    }
                    .buttonStyle(Chip())
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CameraPreview: NSViewRepresentable {
    final class Box: NSView {
        let session = AVCaptureSession()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            if let cam = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input) {
                session.addInput(input)
            }
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.connection?.automaticallyAdjustsVideoMirroring = false
            preview.connection?.isVideoMirrored = true
            layer = preview
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
        }
        required init?(coder: NSCoder) { nil }
        deinit { let s = session; DispatchQueue.global(qos: .utility).async { s.stopRunning() } }
    }
    func makeNSView(context: Context) -> Box { Box() }
    func updateNSView(_ v: Box, context: Context) {}
}
