import SwiftUI
import WidgetKit

struct NingmengWidgetView: View {
    var entry: NingmengEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let snap = entry.snapshot
        switch family {
        case .systemSmall:
            SmallMonitor(snapshot: snap)
        case .systemMedium:
            MediumMonitor(snapshot: snap)
        default:
            LargeMonitor(snapshot: snap)
        }
    }
}

private struct SmallMonitor: View {
    var snapshot: MetricsSnapshot

    var body: some View {
        let style = snapshot.monitorStyle
        VStack(alignment: .leading, spacing: 6) {
            if style != .ring {
                TitleRow(title: "CPU", showsLogo: true)
            }
            Spacer(minLength: 0)
            if style == .list {
                Text(Format.percent(snapshot.cpuPercent))
                    .font(.system(size: 34, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            } else {
                RingGauge(fraction: snapshot.cpuFraction, color: Palette.cpu(style), lineWidth: 7) {
                    VStack(spacing: 0) {
                        Text(Format.percent(snapshot.cpuPercent))
                            .font(.system(size: 16, weight: .bold))
                            .monospacedDigit()
                        Text("CPU")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 78)
            }
            Text("\(Format.temp(snapshot.temperatureC)) · 风扇 \(Format.rpmValue(snapshot.fanRPM))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

private struct MediumMonitor: View {
    var snapshot: MetricsSnapshot

    var body: some View {
        let style = snapshot.monitorStyle
        VStack(alignment: .leading, spacing: 8) {
            TitleRow(title: "概览", showsLogo: style != .ring)
            switch style {
            case .list:
                HStack(alignment: .top, spacing: 12) {
                    metric("CPU", Format.percent(snapshot.cpuPercent), snapshot.steadyText)
                    memoryColumn(snapshot)
                }
                HStack(spacing: 12) {
                    metric("温度", Format.temp(snapshot.temperatureC), snapshot.sensorCaption)
                    metric("磁盘", Format.percent(snapshot.diskUsedFraction), Format.diskAvailable(snapshot.diskFree))
                }
                Text(Format.ratePair(down: snapshot.netDown, up: snapshot.netUp))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            case .ring:
                HStack(spacing: 12) {
                    RingGauge(fraction: snapshot.cpuFraction, color: Palette.cpu(.ring), lineWidth: 8) {
                        VStack(spacing: 0) {
                            Text(Format.percent(snapshot.cpuPercent))
                                .font(.system(size: 16, weight: .bold))
                                .monospacedDigit()
                            Text("CPU").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        memoryColumn(snapshot)
                        Text("温度 \(Format.temp(snapshot.temperatureC))")
                            .font(.system(size: 12))
                        Text("磁盘 \(Format.diskAvailable(snapshot.diskFree))")
                            .font(.system(size: 12))
                        Text(Format.ratePair(down: snapshot.netDown, up: snapshot.netUp))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            case .segments:
                compactSegment("CPU", snapshot.cpuFraction, Format.percent(snapshot.cpuPercent), Palette.cpu(.segments))
                memorySegment(snapshot)
                compactSegment("磁盘", snapshot.diskUsedFraction, Format.percent(snapshot.diskUsedFraction), Palette.disk(.segments))
            }
        }
    }
}

private struct LargeMonitor: View {
    var snapshot: MetricsSnapshot

    var body: some View {
        let style = snapshot.monitorStyle
        VStack(alignment: .leading, spacing: 8) {
            TitleRow(title: "全部读数", showsLogo: style != .ring)
            switch style {
            case .list:
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CPU").font(.system(size: 11)).foregroundStyle(.secondary)
                        Text(Format.percent(snapshot.cpuPercent))
                            .font(.system(size: 28, weight: .bold))
                            .monospacedDigit()
                        Text(snapshot.steadyText).font(.system(size: 11)).foregroundStyle(.secondary)
                        Sparkline(values: snapshot.cpuHistory, color: Palette.cpu(.list))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    memoryColumn(snapshot).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 12) {
                    metric("CPU 温度", Format.temp(snapshot.temperatureC), snapshot.sensorCaption)
                    metric("磁盘", Format.percent(snapshot.diskUsedFraction), Format.diskAvailable(snapshot.diskFree))
                }
                Text(Format.ratePair(down: snapshot.netDown, up: snapshot.netUp))
                    .font(.system(size: 12))
                    .monospacedDigit()
            case .ring:
                HStack {
                    Spacer(minLength: 0)
                    ZStack {
                        miniStat("温度", Format.temp(snapshot.temperatureC)).offset(y: -62)
                        miniStat("风扇", Format.rpmValue(snapshot.fanRPM)).offset(x: -78, y: -8)
                        miniStat("内存", Format.percent(snapshot.memoryFraction)).offset(x: -70, y: 52)
                        miniStat("磁盘", Format.percent(snapshot.diskUsedFraction)).offset(x: 74, y: 46)
                        ReleasePill(color: Palette.button(.ring)).offset(y: 28)
                        RingGauge(fraction: snapshot.cpuFraction, color: Palette.cpu(.ring), lineWidth: 8) {
                            VStack(spacing: 0) {
                                Text(Format.percent(snapshot.cpuPercent))
                                    .font(.system(size: 18, weight: .bold))
                                    .monospacedDigit()
                                Text("CPU").font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 92, height: 92)
                    }
                    .frame(height: 168)
                    Spacer(minLength: 0)
                }
                Text(Format.ratePair(down: snapshot.netDown, up: snapshot.netUp))
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
            case .segments:
                labeledSegment("CPU", snapshot.steadyText, snapshot.cpuFraction, Format.percent(snapshot.cpuPercent), Palette.cpu(.segments))
                memorySegment(snapshot, pair: Format.memoryPair(used: snapshot.memoryUsed, total: snapshot.memoryTotal))
                labeledSegment("磁盘", Format.diskAvailable(snapshot.diskFree), snapshot.diskUsedFraction, Format.percent(snapshot.diskUsedFraction), Palette.disk(.segments))
                labeledSegment("温度", snapshot.sensorCaption, snapshot.tempFraction, Format.temp(snapshot.temperatureC), Palette.temperature(.segments))
                Text(Format.ratePair(down: snapshot.netDown, up: snapshot.netUp))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
    }
}

private struct TitleRow: View {
    var title: String
    var showsLogo: Bool

    var body: some View {
        HStack(spacing: 4) {
            if showsLogo {
                Image("Logo")
                    .resizable()
                    .frame(width: 14, height: 14)
                Text("柠檬")
                    .font(.system(size: 12, weight: .semibold))
            }
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}

private struct ReleasePill: View {
    var color: Color

    var body: some View {
        Button(intent: ReleaseMemoryIntent()) {
            Text("释放")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(color))
        }
        .buttonStyle(.plain)
    }
}

@ViewBuilder
private func metric(_ title: String, _ value: String, _ caption: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
        Text(value).font(.system(size: 18, weight: .bold)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
        Text(caption).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
}

@ViewBuilder
private func memoryColumn(_ snapshot: MetricsSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
            Text("内存").font(.system(size: 11)).foregroundStyle(.secondary)
            ReleasePill(color: Palette.button(snapshot.monitorStyle))
        }
        Text(Format.percent(snapshot.memoryFraction))
            .font(.system(size: 18, weight: .bold))
            .monospacedDigit()
        Text(Format.memoryPair(used: snapshot.memoryUsed, total: snapshot.memoryTotal))
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

@ViewBuilder
private func compactSegment(_ title: String, _ fraction: Double, _ value: String, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        HStack {
            Text(title).font(.system(size: 12, weight: .medium))
            Spacer(minLength: 0)
            Text(value).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        SegmentBar(fraction: fraction, color: color, count: 12)
    }
}

@ViewBuilder
private func memorySegment(_ snapshot: MetricsSnapshot, pair: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
            Text("内存").font(.system(size: 12, weight: .medium))
            if let pair {
                Text(pair).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(Format.percent(snapshot.memoryFraction))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
            ReleasePill(color: Palette.button(snapshot.monitorStyle))
        }
        SegmentBar(fraction: snapshot.memoryFraction, color: Palette.memory(snapshot.monitorStyle), count: 12)
    }
}

@ViewBuilder
private func labeledSegment(_ title: String, _ detail: String, _ fraction: Double, _ value: String, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        HStack {
            Text(title).font(.system(size: 12, weight: .medium))
            Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 0)
            Text(value).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        HStack(spacing: 8) {
            SegmentBar(fraction: fraction, color: color)
            MiniRing(fraction: fraction, color: color, label: value)
        }
    }
}

private func miniStat(_ title: String, _ value: String) -> some View {
    VStack(spacing: 0) {
        Text(title).font(.system(size: 8)).foregroundStyle(.secondary)
        Text(value).font(.system(size: 11, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
    }
    .frame(width: 52, height: 40)
    .background(Circle().fill(Color.primary.opacity(0.06)))
}
