import AppKit
import SwiftUI

struct PanelMaterial: NSViewRepresentable {
    var intensity: Double

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        view.alphaValue = CGFloat(intensity)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.alphaValue = CGFloat(intensity)
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
    }
}

struct PanelChrome<Content: View>: View {
    var transparency: Double
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .circular)
    }

    var body: some View {
        content
            .background {
                ZStack {
                    PanelMaterial(intensity: materialIntensity)
                    Color(nsColor: .windowBackgroundColor).opacity(solidOpacity)
                }
            }
            .clipShape(shape)
            .overlay(
                shape.stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .background {
                // Outward-only drop shadow around the panel rect, punched out
                // inside so it never darkens the translucent frosted glass.
                ZStack {
                    shape
                        .fill(Color.black)
                        .shadow(
                            color: Color.black.opacity(scheme == .dark ? 0.50 : 0.20),
                            radius: 12,
                            x: 0,
                            y: 5
                        )
                    shape
                        .fill(Color.black)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
                .allowsHitTesting(false)
            }
    }

    /// Slider 0.15...0.85 mapped to 0...1 (higher = more see-through).
    private var t: Double {
        min(1, max(0, (transparency - 0.15) / 0.70))
    }

    /// VisualEffectView alpha: nearly solid at low transparency, airy at high.
    private var materialIntensity: Double {
        0.92 - t * 0.72
    }

    /// Solid tint on top of the material; drops quickly so the slider is obvious.
    private var solidOpacity: Double {
        0.78 * (1 - t) * (1 - t)
    }
}

struct HeaderBar: View {
    var style: MonitorStyle

    var body: some View {
        HStack(spacing: 6) {
            Image("Logo")
                .resizable()
                .frame(width: 18, height: 18)
            Text("柠檬")
                .font(.system(size: 14, weight: .semibold))
            Text("系统状态")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("实时")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.button(style))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

struct FooterBar: View {
    var settings: () -> Void
    var quit: () -> Void

    var body: some View {
        HStack {
            Button("设置", action: settings)
            Spacer(minLength: 0)
            Button("退出", action: quit)
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}

struct PillButton: View {
    var title: String
    var color: Color
    var enabled: Bool = true
    var help: String = ""
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(color.opacity(enabled ? 1 : 0.35)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
    }
}

struct LetterBadge: View {
    var letter: String
    var tint: Color

    var body: some View {
        Text(letter)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(tint))
    }
}

struct TopAppList: View {
    var apps: [MemoryApp]
    var color: Color
    var quit: (MemoryApp) -> Void
    @State private var pending: MemoryApp?

    var body: some View {
        let peak = max(apps.map(\.bytes).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 7) {
            ForEach(apps) { app in
                HStack(spacing: 8) {
                    LetterBadge(letter: app.letter, tint: app.tint)
                    Text(app.name)
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(width: 104, alignment: .leading)
                    BarTrack(fraction: Double(app.bytes) / Double(peak), color: color)
                        .frame(maxWidth: .infinity)
                    Text(Format.memoryAmount(app.bytes))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(width: 58, alignment: .trailing)
                    Button("关闭") { pending = app }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(color)
                        .help("强制退出这个应用")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .alert(
            pending.map { "要强制退出“\($0.name)”吗？" } ?? "要强制退出这个应用吗？",
            isPresented: Binding(
                get: { pending != nil },
                set: { if !$0 { pending = nil } }
            )
        ) {
            Button("取消", role: .cancel) { pending = nil }
            Button("强制退出", role: .destructive) {
                if let pending {
                    quit(pending)
                }
                pending = nil
            }
        } message: {
            Text("强制退出可能会丢失还没保存的内容。")
        }
    }
}

struct JunkRow: View {
    var state: JunkState
    var color: Color
    var action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(amount)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
            Text(caption)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            PillButton(
                title: button,
                color: color,
                enabled: canClean,
                help: "把用户缓存和日志移到废纸篓",
                action: action
            )
        }
        .padding(.top, 4)
    }

    private var amount: String {
        switch state {
        case .idle, .scanning: "…"
        case .ready(let bytes): Format.junkAmount(bytes)
        case .cleaning: "…"
        }
    }

    private var caption: String {
        switch state {
        case .idle, .scanning: "正在统计"
        case .ready: "垃圾可清理"
        case .cleaning: "正在移到废纸篓"
        }
    }

    private var button: String {
        switch state {
        case .cleaning: "清理中"
        case .scanning, .idle: "清理"
        case .ready: "清理"
        }
    }

    private var canClean: Bool {
        if case .ready(let bytes) = state { return bytes > 0 }
        return false
    }
}

struct SoftCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55))
            )
    }
}
