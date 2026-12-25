import SwiftUI

struct PanelView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PanelChrome(transparency: model.transparency) {
            VStack(spacing: 0) {
                HeaderBar(style: model.style)
                Group {
                    switch model.style {
                    case .list:
                        StyleListView(model: model)
                    case .ring:
                        StyleRingView(model: model)
                    case .segments:
                        StyleSegmentsView(model: model)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
                FooterBar(
                    settings: { model.showSettings() },
                    quit: { model.quit() }
                )
            }
            .frame(width: 360)
        }
        // Always reserve the halo margin so toggling the glow does not resize the panel.
        .padding(FlowGlowOverlay.outset)
        .overlay {
            if model.style == .ring && model.flowGlowEnabled && model.panelOpen {
                FlowGlowOverlay(
                    cornerRadius: 22,
                    isActive: model.panelOpen,
                    isLight: scheme == .light
                )
            }
        }
    }
}
