import SwiftUI

struct LoginPage: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "开机启动项",
                subtitle: "查看并关闭开机或登录时自动启动的应用和后台服务。关闭后可以随时重新开启，不删除文件。"
            ) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索", text: Binding(
                        get: { model.login.query },
                        set: { model.login.query = $0 }
                    ))
                        .textFieldStyle(.plain)
                        .frame(width: 120)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: Capsule())
            }
            if model.login.scanning && model.login.entries.isEmpty {
                Text("正在读取启动项…")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        table(title: "应用启动项", entries: model.login.apps, empty: "没有读到应用登录项")
                        table(title: "后台服务项（用户 LaunchAgents）", entries: model.login.agents + model.login.system, empty: "没有用户后台服务")
                    }
                }
            }
            if !model.login.message.isEmpty {
                Text(model.login.message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Text("部分登录项由系统管理，可能需要在「系统设置 › 通用 › 登录项」中确认。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.login.scanIfNeeded() }
    }

    private func table(title: String, entries: [LoginEntry], empty: String) -> some View {
        Card {
            VStack(spacing: 0) {
                HStack {
                    Text(title).frame(maxWidth: .infinity, alignment: .leading)
                    Text("位置").frame(width: 220, alignment: .leading)
                    Text("状态").frame(width: 72, alignment: .trailing)
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                Divider()
                if entries.isEmpty {
                    Text(empty)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                } else {
                    ForEach(entries) { entry in
                        HStack {
                            Text(entry.name)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(entry.location)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(width: 220, alignment: .leading)
                            if entry.kind == .system || !entry.toggleable {
                                Text("只读")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 72, alignment: .trailing)
                            } else {
                                Toggle("", isOn: Binding(
                                    get: { entry.enabled },
                                    set: { _ in model.login.toggle(entry.id) }
                                ))
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .tint(Palette.accent)
                                .frame(width: 72, alignment: .trailing)
                            }
                        }
                        .font(.system(size: 13))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        Divider().padding(.leading, 16)
                    }
                }
            }
        }
    }
}
