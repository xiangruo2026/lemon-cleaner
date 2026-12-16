import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas(scheme))
                .overlay { permissionOverlay }
        }
        .background(Palette.sidebar(scheme))
        .background(WindowStyler())
        .frame(minWidth: 960, minHeight: 640)
        .onAppear { model.start() }
        .onChange(of: model.clean.phase) { _, phase in
            if phase == .done { model.refreshDisk() }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image("Logo")
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("青零")
                    .font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .padding(.top, 36)
            .padding(.bottom, 14)
            ForEach([AppPage.clean, .space, .privacy, .uninstall, .login]) { page in
                navButton(page)
            }
            Spacer()
            navButton(.settings)
                .padding(.bottom, 16)
        }
        .frame(width: 208)
        .background(Palette.sidebar(scheme))
    }

    private func navButton(_ page: AppPage) -> some View {
        let selected = model.page == page
        return Button { model.page = page } label: {
            HStack(spacing: 8) {
                Image(systemName: page.symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(page.tint)
                    .frame(width: 20)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.82))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(selected ? Palette.selection(scheme) : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch model.page {
        case .clean:
            CleanPage(model: model)
        case .space:
            SpacePage(model: model)
        case .privacy:
            PrivacyPage(model: model)
        case .uninstall:
            UninstallPage(model: model)
        case .login:
            LoginPage(model: model)
        case .settings:
            SettingsPage(model: model)
        }
    }

    @ViewBuilder
    private var permissionOverlay: some View {
        if model.showPermission {
            ZStack {
                Color.black.opacity(scheme == .dark ? 0.45 : 0.18)
                PermissionCard(model: model)
            }
        }
    }
}
