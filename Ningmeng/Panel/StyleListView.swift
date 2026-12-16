import SwiftUI

struct StyleListView: View {
    @Bindable var model: AppModel

    var body: some View {
        let snap = model.snapshot
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                SoftCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CPU")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(Format.percent(snap.cpuPercent))
                            .font(.system(size: 32, weight: .bold))
                            .monospacedDigit()
                        Sparkline(values: snap.cpuHistory, color: Palette.cpu(.list))
                    }
                }
                SoftCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CPU 温度")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(Format.temp(snap.temperatureC))
                            .font(.system(size: 32, weight: .bold))
                            .monospacedDigit()
                        Text(snap.sensorCaption)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("内存")
                        .font(.system(size: 13))
                    Spacer(minLength: 0)
                    Text(Format.percent(snap.memoryFraction))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                    PillButton(title: "释放", color: Palette.button(.list), help: "清理磁盘缓存，不需要密码") {
                        model.releaseMemory()
                    }
                }
                BarTrack(fraction: snap.memoryFraction, color: Palette.memory(.list))
            }

            TopAppList(apps: model.topApps, color: Palette.appBar(.list), quit: { model.forceQuit($0) })

            Button {
                model.openQingling()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("磁盘")
                            .font(.system(size: 13))
                        Spacer(minLength: 0)
                        Text(Format.diskAvailable(snap.diskFree))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    BarTrack(fraction: snap.diskUsedFraction, color: Palette.disk(.list))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("打开青零")

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("网络")
                        .font(.system(size: 13))
                    Spacer(minLength: 0)
                    Text(Format.ratePair(down: snap.netDown, up: snap.netUp))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                BarTrack(fraction: networkFraction(snap), color: Palette.network(.list))
            }

            JunkRow(state: model.junkState, color: Palette.button(.list)) {
                model.cleanJunk()
            }
        }
    }

    private func networkFraction(_ snap: MetricsSnapshot) -> Double {
        min(1, (snap.netDown + snap.netUp) / 10_000_000)
    }
}
