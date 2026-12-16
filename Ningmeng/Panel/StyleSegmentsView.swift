import SwiftUI

struct StyleSegmentsView: View {
    @Bindable var model: AppModel

    var body: some View {
        let snap = model.snapshot
        VStack(alignment: .leading, spacing: 14) {
            segment(
                title: "CPU",
                detail: snap.steadyText,
                value: Format.percent(snap.cpuPercent),
                fraction: snap.cpuFraction,
                color: Palette.cpu(.segments),
                ring: Format.percent(snap.cpuPercent)
            )

            VStack(alignment: .leading, spacing: 8) {
                segment(
                    title: "内存",
                    detail: Format.memoryPair(used: snap.memoryUsed, total: snap.memoryTotal),
                    value: Format.percent(snap.memoryFraction),
                    fraction: snap.memoryFraction,
                    color: Palette.memory(.segments),
                    ring: Format.percent(snap.memoryFraction),
                    release: true
                )
                TopAppList(apps: model.topApps, color: Palette.appBar(.segments), quit: { model.forceQuit($0) })
            }

            Button {
                model.openQingling()
            } label: {
                segment(
                    title: "磁盘",
                    detail: Format.diskAvailable(snap.diskFree),
                    value: Format.percent(snap.diskUsedFraction),
                    fraction: snap.diskUsedFraction,
                    color: Palette.disk(.segments),
                    ring: Format.percent(snap.diskUsedFraction)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("打开青零")

            VStack(alignment: .leading, spacing: 4) {
                segment(
                    title: "CPU 温度",
                    detail: snap.sensorCaption,
                    value: Format.temp(snap.temperatureC),
                    fraction: snap.tempFraction,
                    color: Palette.temperature(.segments),
                    ring: Format.temp(snap.temperatureC)
                )
                Text("网络  \(Format.ratePair(down: snap.netDown, up: snap.netUp))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            JunkRow(state: model.junkState, color: Palette.button(.segments)) {
                model.cleanJunk()
            }
        }
    }

    private func segment(
        title: String,
        detail: String,
        value: String,
        fraction: Double,
        color: Color,
        ring: String,
        release: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                if release {
                    PillButton(title: "释放", color: Palette.button(.segments), help: "清理磁盘缓存，不需要密码") {
                        model.releaseMemory()
                    }
                }
            }
            HStack(spacing: 8) {
                SegmentBar(fraction: fraction, color: color)
                MiniRing(fraction: fraction, color: color, label: ring)
            }
        }
    }
}
