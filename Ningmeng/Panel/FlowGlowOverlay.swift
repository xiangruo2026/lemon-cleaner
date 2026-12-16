import SwiftUI

/// Border comet glow matching antigravity-context-viewer composer-glow.js defaults.
/// Arc-length perimeter on a SwiftUI (y-down) canvas, Google four-color spectrum,
/// thin core + outward halo. Animation runs only while isActive is true.
struct FlowGlowOverlay: View {
    var cornerRadius: CGFloat = 22
    var isActive: Bool
    var isLight: Bool = false

    private let periodSec: Double = 3.8
    private let arcRatio: Double = 0.74
    private let lineWidth: CGFloat = 1.7
    private let glowIntensity: Double = 0.92
    private let brightness: Double = 1.35
    private let sharpness: Double = 0.72
    /// video preset weights: blue, green, yellow, red
    private let weights = (blue: 0.54, green: 0.18, yellow: 0.09, red: 0.19)

    var body: some View {
        TimelineView(.animation(minimumInterval: isActive ? 1.0 / 28.0 : 3600, paused: !isActive)) { timeline in
            Canvas { context, size in
                guard isActive, size.width > 2, size.height > 2 else { return }
                let phase = timeline.date.timeIntervalSinceReferenceDate / periodSec
                let p = phase - floor(phase)
                var ctx = context
                FlowGlowRenderer.draw(
                    context: &ctx,
                    size: size,
                    cornerRadius: cornerRadius,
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
        phase: Double,
        arcRatio: Double,
        lineWidth: CGFloat,
        glowIntensity: Double,
        brightness: Double,
        sharpness: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double),
        isLight: Bool
    ) {
        // Keep the geometric border on the panel edge; halo expands outward via normals.
        let inset: CGFloat = 1.0
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
        let radius = min(cornerRadius, min(rect.width, rect.height) / 2 - 1)
        let samples = perimeterSamples(rect: rect, radius: radius, count: 192)
        guard samples.count > 4 else { return }

        let sharpNorm = min(1, max(0, sharpness))
        let bright = min(2.2, max(0.5, brightness))
        let haloGain = max(0, glowIntensity)
        let coreHalf = lineWidth * (0.40 + (1 - sharpNorm) * 0.28)

        if haloGain > 0.001 {
            strokeComet(
                context: &context,
                samples: samples,
                phase: phase,
                arcRatio: arcRatio,
                lineWidth: lineWidth + CGFloat(8 + 14 * haloGain) * CGFloat(1.15 - 0.6 * sharpNorm),
                alphaScale: 0.11 * haloGain * bright,
                brightness: bright,
                weights: weights,
                outward: 3.0 + 4.0 * haloGain
            )
            strokeComet(
                context: &context,
                samples: samples,
                phase: phase,
                arcRatio: arcRatio,
                lineWidth: lineWidth + CGFloat(3.0 + 5 * haloGain) * CGFloat(1.1 - 0.5 * sharpNorm),
                alphaScale: 0.24 * haloGain * bright,
                brightness: bright,
                weights: weights,
                outward: 1.2 + 1.8 * haloGain
            )
        }

        strokeComet(
            context: &context,
            samples: samples,
            phase: phase,
            arcRatio: arcRatio,
            lineWidth: lineWidth + 1.4,
            alphaScale: 0.38 * bright * (isLight ? 0.75 : 1.0),
            brightness: bright,
            weights: weights,
            outward: 0.4
        )

        strokeComet(
            context: &context,
            samples: samples,
            phase: phase,
            arcRatio: arcRatio,
            lineWidth: max(1.0, coreHalf * 2),
            alphaScale: (1.20 + 0.25 * sharpNorm) * bright,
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
        var path = Path()
        var started = false
        var lastColor: Color?
        var segmentCount = 0

        for i in 0..<samples.count {
            let cur = samples[i]
            let nxt = samples[(i + 1) % samples.count]
            let env = smoothCometEnvelope(s: cur.s, center: phase, arcRatio: arcRatio)
            if env < 0.03 {
                if started {
                    context.stroke(
                        path,
                        with: .color(lastColor ?? .clear),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                    )
                }
                started = false
                path = Path()
                segmentCount = 0
                continue
            }

            var rgb = sampleGooglePeriodic(u: fract(cur.s - phase + 0.5), weights: weights)
            if whiteMix > 0 {
                rgb = (
                    rgb.0 + (1 - rgb.0) * whiteMix,
                    rgb.1 + (1 - rgb.1) * whiteMix,
                    rgb.2 + (1 - rgb.2) * whiteMix
                )
            }
            let color = Color(
                red: rgb.0,
                green: rgb.1,
                blue: rgb.2,
                opacity: min(1.0, env * alphaScale)
            )
            let p0 = offset(cur.point, normal: cur.normal, amount: outward)
            let p1 = offset(nxt.point, normal: nxt.normal, amount: outward)

            if !started {
                path.move(to: p0)
                started = true
            }
            path.addLine(to: p1)
            lastColor = color
            segmentCount += 1

            // Flush often so the spectrum travels with arc length instead of one flat stroke color.
            if segmentCount >= 2 {
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                )
                path = Path()
                path.move(to: p1)
                segmentCount = 0
            }
        }
        if started {
            context.stroke(
                path,
                with: .color(lastColor ?? .clear),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private static func offset(_ p: CGPoint, normal: CGVector, amount: Double) -> CGPoint {
        guard amount > 0.001 else { return p }
        return CGPoint(x: p.x + CGFloat(normal.dx * amount), y: p.y + CGFloat(normal.dy * amount))
    }

    /// Clockwise samples starting at bottom edge, y-down (SwiftUI / CoreGraphics).
    static func perimeterSamples(rect: CGRect, radius: CGFloat, count: Int) -> [PerimeterSample] {
        let r = Double(radius)
        let hx = max(0.001, Double(rect.width) / 2 - r)
        let hy = max(0.001, Double(rect.height) / 2 - r)
        let qArc = 0.5 * Double.pi * r
        let perim = 4 * hx + 4 * hy + 2 * Double.pi * r
        let cx = Double(rect.midX)
        let cy = Double(rect.midY)

        var out: [PerimeterSample] = []
        out.reserveCapacity(count)
        for i in 0..<count {
            let s = Double(i) / Double(count)
            let (pt, n) = pointAndNormal(dist: s * perim, hx: hx, hy: hy, r: r, qArc: qArc, cx: cx, cy: cy)
            out.append(PerimeterSample(point: pt, normal: n, s: s))
        }
        return out
    }

    /// Perimeter parameterization matching composer-glow boxArcParam order, with
    /// corner arcs expressed for y-down so corners stay on the rounded rect.
    private static func pointAndNormal(
        dist: Double, hx: Double, hy: Double, r: Double, qArc: Double, cx: Double, cy: Double
    ) -> (CGPoint, CGVector) {
        var d = dist

        // 1) Bottom edge, left -> right. Outward normal is +Y.
        let bottom = 2 * hx
        if d <= bottom {
            let x = cx - hx + d
            let y = cy + hy + r
            return (CGPoint(x: x, y: y), CGVector(dx: 0, dy: 1))
        }
        d -= bottom

        // 2) Bottom-right corner: from down (+Y) to right (+X), center (cx+hx, cy+hy).
        //    t=0 -> (0,+1), t=π/2 -> (+1,0).
        if d <= qArc {
            let t = d / r
            let nx = sin(t)
            let ny = cos(t)
            return (
                CGPoint(x: cx + hx + r * nx, y: cy + hy + r * ny),
                CGVector(dx: nx, dy: ny)
            )
        }
        d -= qArc

        // 3) Right edge, bottom -> top. Outward normal is +X.
        let right = 2 * hy
        if d <= right {
            let y = cy + hy - d
            return (CGPoint(x: cx + hx + r, y: y), CGVector(dx: 1, dy: 0))
        }
        d -= right

        // 4) Top-right corner: from right (+X) to up (-Y), center (cx+hx, cy-hy).
        //    t=0 -> (+1,0), t=π/2 -> (0,-1).
        if d <= qArc {
            let t = d / r
            let nx = cos(t)
            let ny = -sin(t)
            return (
                CGPoint(x: cx + hx + r * nx, y: cy - hy + r * ny),
                CGVector(dx: nx, dy: ny)
            )
        }
        d -= qArc

        // 5) Top edge, right -> left. Outward normal is -Y.
        let top = 2 * hx
        if d <= top {
            let x = cx + hx - d
            return (CGPoint(x: x, y: cy - hy - r), CGVector(dx: 0, dy: -1))
        }
        d -= top

        // 6) Top-left corner: from up (-Y) to left (-X), center (cx-hx, cy-hy).
        //    t=0 -> (0,-1), t=π/2 -> (-1,0).
        if d <= qArc {
            let t = d / r
            let nx = -sin(t)
            let ny = -cos(t)
            return (
                CGPoint(x: cx - hx + r * nx, y: cy - hy + r * ny),
                CGVector(dx: nx, dy: ny)
            )
        }
        d -= qArc

        // 7) Left edge, top -> bottom. Outward normal is -X.
        let left = 2 * hy
        if d <= left {
            let y = cy - hy + d
            return (CGPoint(x: cx - hx - r, y: y), CGVector(dx: -1, dy: 0))
        }
        d -= left

        // 8) Bottom-left corner: from left (-X) to down (+Y), center (cx-hx, cy+hy).
        //    t=0 -> (-1,0), t=π/2 -> (0,+1).
        let t = min(d, qArc) / r
        let nx = -cos(t)
        let ny = sin(t)
        return (
            CGPoint(x: cx - hx + r * nx, y: cy + hy + r * ny),
            CGVector(dx: nx, dy: ny)
        )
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
        let sCurve = t * t * (3 - 2 * t)
        return 1 - sCurve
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
