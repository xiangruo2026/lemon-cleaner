import SwiftUI

struct RingGauge<Center: View>: View {
    var fraction: Double
    var color: Color
    var lineWidth: CGFloat = 8
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, fraction))))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center()
        }
    }
}

struct MiniRing: View {
    var fraction: Double
    var color: Color
    var label: String

    var body: some View {
        RingGauge(fraction: fraction, color: color, lineWidth: 3.5) {
            Text(label)
                .font(.system(size: 8, weight: .semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(width: 36, height: 36)
    }
}

struct SegmentBar: View {
    var fraction: Double
    var color: Color
    var count: Int = 16
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { index in
                let filled = Double(index) / Double(count) < min(1, max(0, fraction))
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(filled ? color : track)
                    .frame(height: 8)
            }
        }
    }

    private var track: Color {
        scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }
}

struct BarTrack: View {
    var fraction: Double
    var color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        BarShape(fraction: fraction)
            .fill(color)
            .background(
                Capsule().fill(scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
            )
            .frame(height: 6)
    }
}

private struct BarShape: Shape {
    var fraction: Double

    func path(in rect: CGRect) -> Path {
        let width = rect.width * CGFloat(min(1, max(0, fraction)))
        let bar = CGRect(x: 0, y: 0, width: max(width, fraction > 0 ? 4 : 0), height: rect.height)
        return Path(roundedRect: bar, cornerRadius: rect.height / 2)
    }
}

struct Sparkline: View {
    var values: [Double]
    var color: Color

    var body: some View {
        SparklineShape(values: values)
            .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            .frame(height: 26)
    }
}

private struct SparklineShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        let vals = values.isEmpty ? [0, 0] : (values.count == 1 ? [values[0], values[0]] : values)
        let peak = max(vals.max() ?? 1, 8)
        var path = Path()
        for (index, value) in vals.enumerated() {
            let x = rect.width * CGFloat(index) / CGFloat(vals.count - 1)
            let y = rect.height * (1 - CGFloat(value / peak))
            let point = CGPoint(x: x, y: min(max(y, 1), rect.height - 1))
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}
