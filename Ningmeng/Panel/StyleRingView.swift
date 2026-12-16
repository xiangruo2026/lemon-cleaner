import SwiftUI

struct StyleRingView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let snap = model.snapshot
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                satellite(title: "温度", value: Format.temp(snap.temperatureC))
                    .offset(y: -98)
                satellite(title: "风扇", value: Format.rpmValue(snap.fanRPM), caption: "转")
                    .offset(x: -112, y: -38)
                satellite(title: "内存", value: Format.percent(snap.memoryFraction))
                    .offset(x: -108, y: 64)
                Button {
                    model.openQingling()
                } label: {
                    satellite(title: "磁盘", value: Format.diskFreeValue(snap.diskFree), caption: "GB 可用")
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("打开青零")
                .offset(x: 102, y: 70)
                networkBubble(snap)
                    .offset(x: 116, y: -24)
                RingGauge(fraction: snap.cpuFraction, color: Palette.cpu(.ring), lineWidth: 9) {
                    VStack(spacing: 0) {
                        Text(Format.percent(snap.cpuPercent))
                            .font(.system(size: 26, weight: .bold))
                            .monospacedDigit()
                        Text("CPU")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 112, height: 112)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 248)

            JunkRow(state: model.junkState, color: Palette.button(.ring)) {
                model.cleanJunk()
            }

            HStack {
                Text("占内存最多的应用")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                PillButton(title: "释放", color: Palette.button(.ring), help: "清理磁盘缓存，不需要密码") {
                    model.releaseMemory()
                }
            }
            TopAppList(apps: model.topApps, color: Palette.appBar(.ring), quit: { model.forceQuit($0) })
        }
    }

    private func satellite(title: String, value: String, caption: String? = nil) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let caption {
                Text(caption)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .frame(width: 68, height: 68)
        .background(Circle().fill(bubble))
    }

    private func networkBubble(_ snap: MetricsSnapshot) -> some View {
        VStack(spacing: 0) {
            Text("网络")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Text("↓ \(Format.rateNumber(snap.netDown))")
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
            Text("↑ \(Format.rateNumber(snap.netUp))")
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
        }
        .frame(width: 68, height: 68)
        .background(Circle().fill(bubble))
    }

    private var bubble: Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.72)
    }
}
