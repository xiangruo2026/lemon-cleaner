import AppKit
import SwiftUI

/// Border comet glow matching antigravity-context-viewer composer-glow.js defaults.
/// Rendered from the rounded-rect SDF and arc-length perimeter, so the thin core,
/// rim, and outward halo follow the rounded corners and fade instead of ending
/// in a square where a rectangular window would clip a wide stroke.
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
    /// video preset weights: blue, green, yellow, red
    private let weights = (blue: 0.54, green: 0.18, yellow: 0.09, red: 0.19)

    var body: some View {
        TimelineView(.animation(minimumInterval: isActive ? 1.0 / 28.0 : 3600, paused: !isActive)) { timeline in
            Canvas { context, size in
                guard isActive, size.width > 4, size.height > 4 else { return }
                let phase = timeline.date.timeIntervalSinceReferenceDate / periodSec
                let p = phase - floor(phase)
                let scale = context.environment.displayScale
                guard let image = FlowGlowRenderer.image(
                    size: size,
                    scale: max(1, scale),
                    cornerRadius: cornerRadius,
                    margin: Self.outset,
                    phase: p,
                    arcRatio: arcRatio,
                    lineWidth: Double(lineWidth),
                    glowIntensity: glowIntensity,
                    brightness: brightness,
                    sharpness: sharpness,
                    weights: weights,
                    isLight: isLight
                ) else { return }
                context.draw(
                    Image(decorative: image, scale: max(1, scale)),
                    in: CGRect(origin: .zero, size: size)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum FlowGlowRenderer {
    static func image(
        size: CGSize,
        scale: CGFloat,
        cornerRadius: CGFloat,
        margin: CGFloat,
        phase: Double,
        arcRatio: Double,
        lineWidth: Double,
        glowIntensity: Double,
        brightness: Double,
        sharpness: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double),
        isLight: Bool
    ) -> CGImage? {
        let pxW = max(1, Int((size.width * scale).rounded()))
        let pxH = max(1, Int((size.height * scale).rounded()))
        let bytesPerRow = pxW * 4
        var pixels = [UInt8](repeating: 0, count: pxH * bytesPerRow)

        let panel = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        guard panel.width > 4, panel.height > 4 else { return nil }
        let radius = Double(min(cornerRadius, min(panel.width, panel.height) / 2 - 1))
        let halfW = Double(panel.width) / 2
        let halfH = Double(panel.height) / 2
        let cx = Double(panel.midX)
        let cy = Double(panel.midY)

        let sharpNorm = min(1, max(0, sharpness))
        let bright = min(2.2, max(0.5, brightness))
        let haloGain = max(0, glowIntensity)
        let dpr = Double(scale)

        let baseLineCss = lineWidth
        let coreHalf = min(2.4, max(0.38, baseLineCss * (0.68 + (0.40 - 0.68) * sharpNorm)))
        let aaEdge = max(0.58 / dpr, 1.65 + (0.34 - 1.65) * sharpNorm)

        let rimSpread = 3.4 + (0.95 - 3.4) * sharpNorm
        let rimInnerSpread = 1.4 + (0.45 - 1.4) * sharpNorm

        let haloRatio = haloGain / 0.92
        let ratioClamped = min(1, max(0, haloRatio))
        let hiBoost = max(1.0, min(haloRatio, 1.35))
        let sharpSpreadScale = 1.55 + (0.34 - 1.55) * sharpNorm
        let tightSpread = (3.2 + (8.0 - 3.2) * ratioClamped) * hiBoost * sharpSpreadScale
        let innerSpread = 2.6 + (0.72 - 2.6) * sharpNorm
        let wideSpread = (7.2 + (22.0 - 7.2) * ratioClamped) * hiBoost * sharpSpreadScale
        let outerLimit = (38.0 + (114.0 - 38.0) * ratioClamped) * hiBoost * (1.15 + (0.55 - 1.15) * sharpNorm)
        let wideGain = pow(ratioClamped, 1.45) * max(1.0, haloRatio) * 0.92 * (1.28 + (0.20 - 1.28) * sharpNorm)

        let maxOut = Double(margin) + 1
        let minIn = -3.0

        pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            for y in 0..<pxH {
                let py = (Double(y) + 0.5) / dpr
                for x in 0..<pxW {
                    let px = (Double(x) + 0.5) / dpr
                    // Reference coordinates: origin at panel center, y up.
                    let rx = px - cx
                    let ry = cy - py
                    let d = sdRoundedBox(rx, ry, halfW, halfH, radius)
                    if d < minIn || d > maxOut { continue }

                    let s = boxArcParam(rx, ry, halfW, halfH, radius)
                    let sharp = evalBorderLight(s: s, phase: phase, arcRatio: arcRatio, weights: weights)
                    let diffused: (Double, Double, Double, Double)
                    if haloGain > 0.001 {
                        diffused = sampleDiffusedLight(
                            s: s,
                            outerSdfCss: d,
                            sharpNorm: sharpNorm,
                            phase: phase,
                            arcRatio: arcRatio,
                            weights: weights
                        )
                    } else {
                        diffused = sharp
                    }

                    let absD = abs(d)
                    let core = 1 - smoothstep(max(0, coreHalf - aaEdge * 0.35), coreHalf + aaEdge, absD)

                    let rim: Double
                    if d >= 0 {
                        rim = exp(-d / rimSpread) * (0.42 + 0.16 * sharpNorm)
                    } else {
                        rim = exp(d / rimInnerSpread) * (isLight ? 0.14 : 0.22) * (0.42 + 0.16 * sharpNorm)
                    }

                    var tightHalo = 0.0
                    var wideBloom = 0.0
                    if haloGain > 0.001 {
                        if d >= 0 {
                            tightHalo = exp(-d / tightSpread)
                            let window = pow(min(1, max(0, 1 - max(d, 0) / max(8, outerLimit))), 2.15)
                            wideBloom = exp(-d / wideSpread) * window
                        } else {
                            tightHalo = exp(d / innerSpread) * (isLight ? 0.05 : 0.10) * (1 + (0.25 - 1) * sharpNorm)
                        }
                    }

                    // Fade the halo to zero before the reserved margin ends, so the
                    // outer window edge never cuts a visible square.
                    let marginFade = 1 - smoothstep(maxOut - 8, maxOut, d)

                    let whiteMix = (0.10 + (0.035 - 0.10) * min(1, max(0, (bright - 1) / 1.2))) * core
                    let coreLin = (
                        sharp.0 + (sharp.3 - sharp.0) * whiteMix,
                        sharp.1 + (sharp.3 - sharp.1) * whiteMix,
                        sharp.2 + (sharp.3 - sharp.2) * whiteMix
                    )

                    var outR = 0.0
                    var outG = 0.0
                    var outB = 0.0
                    var outA = 0.0

                    if !isLight {
                        let nearEdge = 1 - smoothstep(0, 12, max(0, d))
                        let coreGain = (1.35 + 0.22 * sharpNorm) * bright
                        let rimGain = 0.54 * bright * (0.72 + 0.28 * min(1, max(0, haloGain)))
                        let haloBrightMod = 0.84 + (1.16 - 0.84) * min(1, max(0, (bright - 0.5) / 1.7))
                        var lr = coreLin.0 * (core * coreGain) + sharp.0 * (rim * rimGain)
                            + diffused.0 * nearEdge * (tightHalo * 0.14 * haloGain * haloBrightMod + wideBloom * 0.035 * wideGain)
                        var lg = coreLin.1 * (core * coreGain) + sharp.1 * (rim * rimGain)
                            + diffused.1 * nearEdge * (tightHalo * 0.14 * haloGain * haloBrightMod + wideBloom * 0.035 * wideGain)
                        var lb = coreLin.2 * (core * coreGain) + sharp.2 * (rim * rimGain)
                            + diffused.2 * nearEdge * (tightHalo * 0.14 * haloGain * haloBrightMod + wideBloom * 0.035 * wideGain)
                        let lumMax = max(lr, max(lg, lb))
                        let mappedMax = lumMax / (1 + lumMax * 0.20)
                        if lumMax > 0.00001 {
                            let k = mappedMax / lumMax
                            lr *= k; lg *= k; lb *= k
                        }
                        let lowTail = smoothstep(0.0008, 0.012, mappedMax)
                        outR = min(1, max(0, toSRGB(lr) * lowTail))
                        outG = min(1, max(0, toSRGB(lg) * lowTail))
                        outB = min(1, max(0, toSRGB(lb) * lowTail))
                        outA = max(outR, max(outG, outB))
                        if outA > 0.0015 {
                            outR /= outA
                            outG /= outA
                            outB /= outA
                        } else {
                            outA = 0
                        }
                    } else {
                        let tightW = tightHalo * 0.26 * haloGain
                        let wideW = wideBloom * 0.12 * wideGain
                        let coreAlphaGain = min(1.0, max(0.60, 0.76 + 0.22 * bright + 0.06 * sharpNorm))
                        let rimAlpha = rim * 0.30 * min(1.35, max(0.45, bright * 0.85))
                        outA = min(1, max(0, (core * coreAlphaGain + rimAlpha) * sharp.3 + (tightW + wideW) * diffused.3))
                        if outA > 0.0015 {
                            let coreWeight = core * (1.05 + 0.20 * bright) + rim * 0.42 * bright
                            let haloMix = tightHalo * 0.40 * haloGain + wideBloom * 0.24 * wideGain
                            let denom = max(0.001, coreWeight * sharp.3 + haloMix * diffused.3)
                            let cr = (sharp.0 * coreWeight + diffused.0 * haloMix) / denom
                            let cg = (sharp.1 * coreWeight + diffused.1 * haloMix) / denom
                            let cb = (sharp.2 * coreWeight + diffused.2 * haloMix) / denom
                            outR = min(1, max(0, toSRGB(cr)))
                            outG = min(1, max(0, toSRGB(cg)))
                            outB = min(1, max(0, toSRGB(cb)))
                        } else {
                            outA = 0
                        }
                    }

                    outA *= marginFade
                    if outA <= 0.0015 { continue }

                    let i = y * bytesPerRow + x * 4
                    let a = outA
                    base[i] = UInt8(min(255, max(0, outR * a * 255)).rounded())
                    base[i + 1] = UInt8(min(255, max(0, outG * a * 255)).rounded())
                    base[i + 2] = UInt8(min(255, max(0, outB * a * 255)).rounded())
                    base[i + 3] = UInt8(min(255, max(0, a * 255)).rounded())
                }
            }
        }

        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    static func sdRoundedBox(_ px: Double, _ py: Double, _ bx: Double, _ by: Double, _ r: Double) -> Double {
        let qx = abs(px) - (bx - r)
        let qy = abs(py) - (by - r)
        let ox = max(qx, 0)
        let oy = max(qy, 0)
        return (ox * ox + oy * oy).squareRoot() + min(max(qx, qy), 0) - r
    }

    /// Reference boxArcParam, y-up, origin at center. Returns s in [0, 1).
    static func boxArcParam(_ px: Double, _ py: Double, _ bx: Double, _ by: Double, _ r: Double) -> Double {
        let hx = max(0.001, bx - r)
        let hy = max(0.001, by - r)
        let qArc = 0.5 * Double.pi * r
        let perim = 4 * hx + 4 * hy + 2 * Double.pi * r
        var s = 0.0

        if py < -hy && abs(px) <= hx {
            s = px + hx
        } else if px > hx && py < -hy {
            let a = atan2(py + hy, px - hx)
            s = 2 * hx + r * (a + 0.5 * Double.pi)
        } else if px > hx && abs(py) <= hy {
            s = 2 * hx + qArc + (py + hy)
        } else if px > hx && py > hy {
            let a = atan2(py - hy, px - hx)
            s = 2 * hx + qArc + 2 * hy + r * a
        } else if py > hy && abs(px) <= hx {
            s = 2 * hx + 2 * qArc + 2 * hy + (hx - px)
        } else if px < -hx && py > hy {
            let a = atan2(py - hy, px + hx)
            s = 4 * hx + 2 * qArc + 2 * hy + r * (a - 0.5 * Double.pi)
        } else if px < -hx && abs(py) <= hy {
            s = 4 * hx + 3 * qArc + 2 * hy + (hy - py)
        } else if px < -hx && py < -hy {
            let a = atan2(py + hy, px + hx)
            s = 4 * hx + 3 * qArc + 4 * hy + r * (a + Double.pi)
        } else {
            let dy = hy - abs(py)
            let dx = hx - abs(px)
            if dy < dx {
                s = py < 0
                    ? (px + hx)
                    : (2 * hx + 2 * qArc + 2 * hy + (hx - px))
            } else {
                s = px > 0
                    ? (2 * hx + qArc + (py + hy))
                    : (4 * hx + 3 * qArc + 2 * hy + (hy - py))
            }
        }
        return fract(s / perim)
    }

    static func evalBorderLight(
        s: Double,
        phase: Double,
        arcRatio: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double)
    ) -> (Double, Double, Double, Double) {
        let env = smoothCometEnvelope(s: s, center: phase, arcRatio: arcRatio)
        let colorU = fract(s - phase + 0.5)
        let rgb = sampleGooglePeriodic(u: colorU, weights: weights)
        return (rgb.0 * env, rgb.1 * env, rgb.2 * env, env)
    }

    static func sampleDiffusedLight(
        s: Double,
        outerSdfCss: Double,
        sharpNorm: Double,
        phase: Double,
        arcRatio: Double,
        weights: (blue: Double, green: Double, yellow: Double, red: Double)
    ) -> (Double, Double, Double, Double) {
        let tangScale = 1.05 + (0.44 - 1.05) * sharpNorm
        let sigma = (0.005 + max(outerSdfCss, 0) * 0.00145) * tangScale
        var acc = (0.0, 0.0, 0.0, 0.0)
        var wSum = 0.0
        for i in -4...4 {
            let fi = Double(i)
            let w = exp(-0.5 * (fi * fi) / (1.85 * 1.85))
            let offset = fi * sigma * 0.62
            let c = evalBorderLight(s: fract(s + offset), phase: phase, arcRatio: arcRatio, weights: weights)
            acc.0 += c.0 * w
            acc.1 += c.1 * w
            acc.2 += c.2 * w
            acc.3 += c.3 * w
            wSum += w
        }
        return (acc.0 / wSum, acc.1 / wSum, acc.2 / wSum, acc.3 / wSum)
    }

    static func circDist(_ u: Double, _ b: Double) -> Double {
        fract(u - b + 0.5) - 0.5
    }

    static func fract(_ x: Double) -> Double {
        x - floor(x)
    }

    static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        if edge1 <= edge0 { return x < edge0 ? 0 : 1 }
        let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }

    static func toSRGB(_ c: Double) -> Double {
        pow(max(c, 0), 1 / 2.2)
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
        func lin(_ c: Double) -> Double { pow(max(c, 0), 2.2) }
        let cRed = (lin(0.918), lin(0.263), lin(0.208))
        let cYellow = (lin(0.984), lin(0.737), lin(0.020))
        let cGreen = (lin(0.204), lin(0.659), lin(0.325))
        let cBlue = (lin(0.259), lin(0.522), lin(0.957))
        let cBlueHi = (lin(0.365), lin(0.608), lin(1.000))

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
            return smoothstep(-h, h, d)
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
