import SwiftUI

/// Border comet glow matching antigravity-context-viewer composer-glow.js defaults.
/// The reference SDF algorithm (rounded-rect distance field, arc-length perimeter
/// parameter, periodic Google spectrum, comet envelope, 9-tap tangential blur,
/// core / rim / tight halo / wide bloom) runs per pixel in a Metal shader
/// (Panel/FlowGlow.metal), the same math as the CPU port in commit 84d8c17.
/// Every pixel is independent, so there are no segments or seams and the corners
/// are exactly round. Animation runs only while isActive is true.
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

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 3600, paused: !isActive)) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate / periodSec
                let p = phase - floor(phase)
                Rectangle()
                    .fill(Color.white)
                    .colorEffect(
                        ShaderLibrary.bundle(.main).ningmengFlowGlow(
                            .float2(size),
                            .float4(Float(displayScale), Float(cornerRadius), Float(Self.outset), Float(p)),
                            .float4(Float(arcRatio), Float(lineWidth), Float(glowIntensity), Float(brightness)),
                            .float4(Float(sharpness), isLight ? 1 : 0, 0, 0),
                            .float4(Float(weights.blue), Float(weights.green), Float(weights.yellow), Float(weights.red))
                        )
                    )
                    .opacity(isActive ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
