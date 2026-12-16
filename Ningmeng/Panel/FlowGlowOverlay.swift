import SwiftUI

/// Border comet glow matching antigravity-context-viewer composer-glow.js defaults.
/// Thin strokes follow the rounded-rect perimeter, and the halo is several thin
/// outward bands whose outer contour stays rounded. The overlay includes a
/// transparent margin so the window does not clip those bands into square corners.
/// Animation runs only while isActive is true.
struct FlowGlowOverlay: View {
    /// Transparent margin reserved outside the panel so the outward halo can fade.
    static let outset: CGFloat = 36

    var cornerRadius: CGFloat = 22
    var isActive: Bool
    var isLight: Bool = false

    private let periodSec: Double = 3.8
    private let arcRatio: Double = 0.74
    private let lineWidth: CGFloat = 1.7
    private let glowIntensity: Double = 0.92
    private let brightness: Double = 1.35
    private let sharpness: Double = 0.72
    private let weights = (blue: 0.54, green: 0.18, yellow: 0.09, red: 0.19)

    var body: some View {
        TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 3600, paused: !isActive)) { timeline in
            Canvas { context, size in
                guard isActive, size.width > 4, size.height > 4 else { return }
                let phase = timeline.date.timeIntervalSinceReferenceDate / periodSec
                let p = phase - floor(phase)
                var ctx = context
                FlowGlowRenderer.draw(
                    context: &ctx,
                    size: size,
                    cornerRadius: cornerRadius,
                    margin: Self.outset,
                    phase: p,
                    arcRatio: arcRatio,
                    lineWidth: lineWidth,
                    glowIntensity: glowIntensity,
                    brightness: brightness,
                    sharpness: sharpness,
                    weights: weights,
                    isLight: isLight
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PerimeterSample {
    var point: CGPoint
    var normal: CGVector
    var s: Double
}

private enum FlowGlowRenderer {
    static func draw(
        context: inout GraphicsContext,
        size: CGSize,
        cornerRadius: CGFloat,
        margin: CGFloat,
        phase: Double,
        arcRatio: Double,
        lineWidth: CGFloat,
        glowIntensity: Double,
        brightness: Double,
        sharpness: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double),
        isLight: Bool
    ) {
        let panel = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        guard panel.width > 4, panel.height > 4 else { return }
        let radius = min(cornerRadius, min(panel.width, panel.height) / 2 - 1)
        let samples = perimeterSamples(rect: panel, radius: radius, count: 140)
        guard samples.count > 4 else { return }

        let sharpNorm = min(1, max(0, sharpness))
        let bright = min(2.2, max(0.5, brightness))
        let haloGain = max(0, glowIntensity)

        // Outward bands. Each band is a thin stroke on a rounded offset of the
        // border, so corners stay circular instead of filling the square clip.
        if haloGain > 0.001 {
            let bands: [(offset: Double, width: CGFloat, alpha: Double)] = [
                (18.0, 7.0, 0.035),
                (12.0, 5.5, 0.055),
                (7.5, 4.2, 0.09),
                (4.2, 3.2, 0.15),
                (2.0, 2.4, 0.22),
            ]
            for band in bands {
                strokeComet(
                    context: &context,
                    samples: samples,
                    phase: phase,
                    arcRatio: arcRatio,
                    lineWidth: band.width,
                    alphaScale: band.alpha * haloGain * bright * (isLight ? 0.9 : 1.0),
                    brightness: bright,
                    weights: weights,
                    outward: band.offset
                )
            }
        }

        // Rim highlight hugging the outside of the border.
        strokeComet(
            context: &context,
            samples: samples,
            phase: phase,
            arcRatio: arcRatio,
            lineWidth: lineWidth + 1.1,
            alphaScale: 0.42 * bright * (isLight ? 0.8 : 1.0),
            brightness: bright,
            weights: weights,
            outward: 0.45
        )

        // Thin bright core on the border.
        let coreHalf = lineWidth * (0.40 + (1 - sharpNorm) * 0.28)
        strokeComet(
            context: &context,
            samples: samples,
            phase: phase,
            arcRatio: arcRatio,
            lineWidth: max(1.1, coreHalf * 2),
            alphaScale: (1.15 + 0.22 * sharpNorm) * bright,
            brightness: bright,
            weights: weights,
            outward: 0,
            coreBoost: true
        )
    }

    private static func strokeComet(
        context: inout GraphicsContext,
        samples: [PerimeterSample],
        phase: Double,
        arcRatio: Double,
        lineWidth: CGFloat,
        alphaScale: Double,
        brightness: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double),
        outward: Double,
        coreBoost: Bool = false
    ) {
        let whiteMix = coreBoost ? max(0.035, 0.10 - (brightness - 1.0) * 0.05) : 0.0
        let count = samples.count
        var index = 0
        while index < count {
            let env = smoothCometEnvelope(s: samples[index].s, center: phase, arcRatio: arcRatio)
            if env < 0.03 {
                index += 1
                continue
            }
            var path = Path()
            let start = offset(samples[index].point, normal: samples[index].normal, amount: outward)
            path.move(to: start)
            var lastColor = color(at: samples[index].s, env: env, phase: phase, alphaScale: alphaScale, whiteMix: whiteMix, weights: weights)
            var drawn = 0
            var cursor = index
            while cursor < count {
                let cur = samples[cursor]
                let envCur = smoothCometEnvelope(s: cur.s, center: phase, arcRatio: arcRatio)
                if envCur < 0.03 { break }
                let nextIndex = cursor + 1
                let nxt = samples[nextIndex % count]
                let p1 = offset(nxt.point, normal: nxt.normal, amount: outward)
                path.addLine(to: p1)
                lastColor = color(at: cur.s, env: envCur, phase: phase, alphaScale: alphaScale, whiteMix: whiteMix, weights: weights)
                drawn += 1
                cursor += 1
                if drawn >= 3 || nextIndex == count {
                    context.stroke(
                        path,
                        with: .color(lastColor),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                    )
                    path = Path()
                    path.move(to: p1)
                    drawn = 0
                }
            }
            if drawn > 0 {
                context.stroke(
                    path,
                    with: .color(lastColor),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                )
            }
            index = max(cursor, index + 1)
        }
    }

    private static func color(
        at s: Double,
        env: Double,
        phase: Double,
        alphaScale: Double,
        whiteMix: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double)
    ) -> Color {
        var rgb = sampleGooglePeriodic(u: fract(s - phase + 0.5), weights: weights)
        if whiteMix > 0 {
            rgb = (
                rgb.0 + (1 - rgb.0) * whiteMix,
                rgb.1 + (1 - rgb.1) * whiteMix,
                rgb.2 + (1 - rgb.2) * whiteMix
            )
        }
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2, opacity: min(1, env * alphaScale))
    }

    private static func offset(_ p: CGPoint, normal: CGVector, amount: Double) -> CGPoint {
        guard amount > 0.001 else { return p }
        return CGPoint(x: p.x + CGFloat(normal.dx * amount), y: p.y + CGFloat(normal.dy * amount))
    }

    /// Samples follow arc length. Straight edges keep the coarse spacing of
    /// `count` samples around the whole perimeter; each corner arc gets extra
    /// points (about one every 2.5 pt, at least 10 per quarter turn) so the
    /// corners stay round instead of turning into a few straight chords.
    static func perimeterSamples(rect: CGRect, radius: CGFloat, count: Int) -> [PerimeterSample] {
        let r = Double(radius)
        let hx = max(0.001, Double(rect.width) / 2 - r)
        let hy = max(0.001, Double(rect.height) / 2 - r)
        let qArc = 0.5 * Double.pi * r
        let perim = 4 * hx + 4 * hy + 2 * Double.pi * r
        let cx = Double(rect.midX)
        let cy = Double(rect.midY)

        let coarseStep = perim / Double(max(1, count))
        let cornerStep = 2.5
        let segments: [(length: Double, isCorner: Bool)] = [
            (2 * hx, false), (qArc, true),
            (2 * hy, false), (qArc, true),
            (2 * hx, false), (qArc, true),
            (2 * hy, false), (qArc, true),
        ]

        var out: [PerimeterSample] = []
        out.reserveCapacity(count + 64)
        var base = 0.0
        for segment in segments {
            let pieces: Int
            if segment.isCorner {
                pieces = max(10, Int((segment.length / cornerStep).rounded(.up)))
            } else {
                pieces = max(1, Int((segment.length / coarseStep).rounded()))
            }
            for i in 0..<pieces {
                let dist = base + segment.length * Double(i) / Double(pieces)
                let (pt, n) = pointAndNormal(dist: dist, hx: hx, hy: hy, r: r, qArc: qArc, cx: cx, cy: cy)
                out.append(PerimeterSample(point: pt, normal: n, s: dist / perim))
            }
            base += segment.length
        }
        return out
    }

    /// y-down canvas coordinates, clockwise from the bottom edge.
    private static func pointAndNormal(
        dist: Double, hx: Double, hy: Double, r: Double, qArc: Double, cx: Double, cy: Double
    ) -> (CGPoint, CGVector) {
        var d = dist
        let bottom = 2 * hx
        if d <= bottom {
            return (CGPoint(x: cx - hx + d, y: cy + hy + r), CGVector(dx: 0, dy: 1))
        }
        d -= bottom
        if d <= qArc {
            let t = d / r
            let nx = sin(t)
            let ny = cos(t)
            return (CGPoint(x: cx + hx + r * nx, y: cy + hy + r * ny), CGVector(dx: nx, dy: ny))
        }
        d -= qArc
        let right = 2 * hy
        if d <= right {
            return (CGPoint(x: cx + hx + r, y: cy + hy - d), CGVector(dx: 1, dy: 0))
        }
        d -= right
        if d <= qArc {
            let t = d / r
            let nx = cos(t)
            let ny = -sin(t)
            return (CGPoint(x: cx + hx + r * nx, y: cy - hy + r * ny), CGVector(dx: nx, dy: ny))
        }
        d -= qArc
        let top = 2 * hx
        if d <= top {
            return (CGPoint(x: cx + hx - d, y: cy - hy - r), CGVector(dx: 0, dy: -1))
        }
        d -= top
        if d <= qArc {
            let t = d / r
            let nx = -sin(t)
            let ny = -cos(t)
            return (CGPoint(x: cx - hx + r * nx, y: cy - hy + r * ny), CGVector(dx: nx, dy: ny))
        }
        d -= qArc
        let left = 2 * hy
        if d <= left {
            return (CGPoint(x: cx - hx - r, y: cy - hy + d), CGVector(dx: -1, dy: 0))
        }
        d -= left
        let t = min(d, qArc) / r
        let nx = -cos(t)
        let ny = sin(t)
        return (CGPoint(x: cx - hx + r * nx, y: cy + hy + r * ny), CGVector(dx: nx, dy: ny))
    }

    static func circDist(_ u: Double, _ b: Double) -> Double {
        fract(u - b + 0.5) - 0.5
    }

    static func fract(_ x: Double) -> Double {
        x - floor(x)
    }

    static func smoothCometEnvelope(s: Double, center: Double, arcRatio: Double) -> Double {
        let halfArc = min(0.5, max(0.075, arcRatio * 0.5))
        let delta = abs(circDist(s, center))
        let feather = max(0.14, halfArc * 0.46)
        let edge = max(0.02, halfArc - feather * 0.25)
        let lo = edge - feather * 0.75
        let hi = min(0.5, edge + feather * 0.45)
        if delta <= lo { return 1 }
        if delta >= hi { return 0 }
        let t = (delta - lo) / max(0.0001, hi - lo)
        return 1 - t * t * (3 - 2 * t)
    }

    static func sampleGooglePeriodic(
        u: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double)
    ) -> (Double, Double, Double) {
        let cRed = (0.918, 0.263, 0.208)
        let cYellow = (0.984, 0.737, 0.020)
        let cGreen = (0.204, 0.659, 0.325)
        let cBlue = (0.259, 0.522, 0.957)
        let cBlueHi = (0.365, 0.608, 1.000)

        let wB = max(0, weights.blue)
        let wG = max(0, weights.green)
        let wY = max(0, weights.yellow)
        let wR = max(0, weights.red)
        let sum = max(0.0001, wB + wG + wY + wR)
        let nb = wB / sum, ng = wG / sum, ny = wY / sum, nr = wR / sum

        let b0 = 0.0
        let b1 = nr
        let b2 = nr + ny
        let b3 = nr + ny + ng

        func maskStep(_ boundary: Double, _ hPair: Double) -> Double {
            let h = max(0.0005, hPair * 0.44)
            let d = circDist(u, boundary)
            if d <= -h { return 0 }
            if d >= h { return 1 }
            let t = (d + h) / (2 * h)
            return t * t * (3 - 2 * t)
        }

        let s0 = maskStep(b0, min(nb, nr))
        let s1 = maskStep(b1, min(nr, ny))
        let s2 = maskStep(b2, min(ny, ng))
        let s3 = maskStep(b3, min(ng, nb))
        let mRed = nr > 0.0001 ? s0 * (1 - s1) : 0
        let mYellow = ny > 0.0001 ? s1 * (1 - s2) : 0
        let mGreen = ng > 0.0001 ? s2 * (1 - s3) : 0
        let mBlue = max(0, min(1, 1 - mRed - mYellow - mGreen))

        let blueCenter = fract(b3 + nb * 0.5)
        let blueLift = exp(-pow(circDist(u, blueCenter) / max(0.08, nb * 0.34), 2))
        let blueTone = (
            cBlue.0 + (cBlueHi.0 - cBlue.0) * 0.45 * blueLift,
            cBlue.1 + (cBlueHi.1 - cBlue.1) * 0.45 * blueLift,
            cBlue.2 + (cBlueHi.2 - cBlue.2) * 0.45 * blueLift
        )
        return (
            mRed * cRed.0 + mYellow * cYellow.0 + mGreen * cGreen.0 + mBlue * blueTone.0,
            mRed * cRed.1 + mYellow * cYellow.1 + mGreen * cGreen.1 + mBlue * blueTone.1,
            mRed * cRed.2 + mYellow * cYellow.2 + mGreen * cGreen.2 + mBlue * blueTone.2
        )
    }
}
