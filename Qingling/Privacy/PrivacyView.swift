import SwiftUI

struct PrivacyPage: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "隐私清理",
                subtitle: "清理浏览器保存的浏览记录、下载记录、Cookie、自动填充和本地存储。清理前请退出相关浏览器。"
            ) {
                SecondaryButton(title: "重新扫描") { model.privacy.scan() }
                    .disabled(model.privacy.scanning || model.privacy.cleaning)
            }
            AccessBanner(model: model)
            if model.privacy.scanning && model.privacy.browsers.isEmpty {
                Text("正在读取浏览器记录…")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Card {
                    VStack(spacing: 0) {
                        headerRow
                        Divider()
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(model.privacy.browsers) { browser in
                                    browserBlock(browser)
                                }
                            }
                        }
                    }
                }
            }
            if !model.privacy.message.isEmpty {
                Text(model.privacy.message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("隐私记录先导出备份到废纸篓中的「青零隐私备份」文件夹，再从浏览器中移除；不清理已保存的密码。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                PrimaryButton(
                    title: model.privacy.cleaning ? "正在清理…" : "清理已选 \(Format.count(model.privacy.selectedCount)) 项",
                    enabled: !model.privacy.cleaning && model.privacy.selectedCount > 0
                ) {
                    model.privacy.requestClean()
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.privacy.scanIfNeeded() }
        .alert("请先退出浏览器", isPresented: Binding(
            get: { model.privacy.showQuitAlert },
            set: { model.privacy.showQuitAlert = $0 }
        )) {
            Button("退出并继续") { model.privacy.quitAndClean() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("\(model.privacy.runningNames.joined(separator: "、")) 正在运行。数据库被占用时，青零会跳过这些文件。")
        }
    }

    private var headerRow: some View {
        HStack {
            Text("浏览器 / 项目").frame(maxWidth: .infinity, alignment: .leading)
            Text("说明").frame(width: 280, alignment: .leading)
            Text("数量").frame(width: 90, alignment: .trailing)
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func browserBlock(_ browser: PrivacyBrowser) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { model.privacy.toggleExpanded(browser.id) } label: {
                    Image(systemName: browser.expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                .buttonStyle(.plain)
                Button { model.privacy.toggleBrowser(browser.id) } label: {
                    CheckBox(mark: model.privacy.browserMark(browser), enabled: model.privacy.browserMark(browser) != .none)
                }
                .buttonStyle(.plain)
                Text(browser.title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(Format.count(browser.count)) 项")
                    .font(.system(size: 13))
                    .frame(width: 90, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            if browser.expanded {
                ForEach(browser.categories) { category in
                    HStack(spacing: 8) {
                        Button { model.privacy.toggleCategory(category.id) } label: {
                            CheckBox(mark: category.selected ? .on : .off, enabled: category.count > 0)
                        }
                        .buttonStyle(.plain)
                        .disabled(category.count == 0)
                        .padding(.leading, 22)
                        Text(category.title)
                            .font(.system(size: 13))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(category.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 280, alignment: .leading)
                        Text("\(Format.count(category.count)) 项")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .frame(width: 90, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                }
            }
            Divider()
        }
    }
}
