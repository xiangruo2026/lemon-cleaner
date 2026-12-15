import SwiftUI

struct PanelView: View {
    @Bindable var model: AppModel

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
    }
}
