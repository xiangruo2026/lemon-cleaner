import AppKit
import SwiftUI

struct UninstallPage: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "应用卸载",
                subtitle: "卸载应用并找出它留下的支持文件、缓存、偏好设置和日志。所有文件移入废纸篓。"
            ) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索应用", text: Binding(
                        get: { model.uninstall.query },
                        set: { model.uninstall.query = $0 }
                    ))
                        .textFieldStyle(.plain)
                        .frame(width: 140)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: Capsule())
            }
            if model.uninstall.scanning && model.uninstall.apps.isEmpty {
                Text("正在列出应用程序…")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Card {
                    HStack(spacing: 0) {
                        list
                            .frame(width: 280)
                        Divider()
                        detail
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            if !model.uninstall.message.isEmpty {
                Text(model.uninstall.message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("如果应用正在运行，会先提示退出。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                PrimaryButton(
                    title: buttonTitle,
                    enabled: model.uninstall.selected != nil && !model.uninstall.working && (model.uninstall.selected?.selectedBytes ?? 0) > 0
                ) {
                    model.uninstall.requestUninstall()
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.uninstall.scanIfNeeded() }
        .alert("应用正在运行", isPresented: Binding(
            get: { model.uninstall.showQuitAlert },
            set: { model.uninstall.showQuitAlert = $0 }
        )) {
            Button("退出并继续") { model.uninstall.quitAndUninstall() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("先退出\(model.uninstall.selected?.name ?? "应用")，再把它移入废纸篓。")
        }
    }

    private var buttonTitle: String {
        if model.uninstall.working { return "正在移入废纸篓…" }
        let bytes = model.uninstall.selected?.selectedBytes ?? 0
        return "卸载并移入废纸篓 \(Format.bytes(bytes))"
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text("应用")
                Spacer()
                Text("大小")
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.uninstall.filtered) { app in
                        Button { model.uninstall.select(app.id) } label: {
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                                    .resizable()
                                    .frame(width: 18, height: 18)
                                Text(app.name)
                                    .lineLimit(1)
                                Spacer()
                                Text(Format.bytes(app.bundleBytes))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(size: 13))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                model.uninstall.selected?.id == app.id ? Palette.accent.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .foregroundStyle(model.uninstall.selected?.id == app.id ? Palette.accent : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 6)
                    }
                }
            }
        }
    }

    private var detail: some View {
        Group {
            if let app = model.uninstall.selected {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name)
                                .font(.system(size: 18, weight: .semibold))
                            Text(meta(app))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Format.bytes(app.selectedBytes))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(app.leftovers) { item in
                                leftoverRow(item)
                            }
                        }
                    }
                }
                .padding(16)
            } else {
                Text("没有找到第三方应用")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func meta(_ app: InstalledApp) -> String {
        var parts: [String] = []
        if !app.version.isEmpty { parts.append("版本 \(app.version)") }
        if let date = app.lastUsed { parts.append("上次打开：\(Format.relativeDay(date))") }
        return parts.joined(separator: " · ")
    }

    private func leftoverRow(_ item: Leftover) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { model.uninstall.toggle(item.path) } label: {
                CheckBox(mark: item.selected ? .on : .off, enabled: item.enabled)
            }
            .buttonStyle(.plain)
            .disabled(!item.enabled)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.kind.title)
                        .font(.system(size: 13))
                    if item.kind == .other {
                        Pill(text: "谨慎", caution: true)
                    }
                }
                Text(item.note.isEmpty ? Format.tilde(item.path) : item.note)
                    .font(.system(size: 11, design: item.note.isEmpty ? .monospaced : .default))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if !item.note.isEmpty {
                    Text(Format.tilde(item.path))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            Text(item.kind == .daemon ? "—" : Format.bytes(item.bytes))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 7)
    }
}
