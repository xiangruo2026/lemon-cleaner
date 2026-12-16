import AppKit
import SwiftUI

struct SettingsPage: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "设置", subtitle: "外观跟随系统浅色和深色，界面仅中文。") { EmptyView() }
            Card {
                VStack(spacing: 0) {
                    row(
                        title: "完全磁盘访问权限",
                        subtitle: model.diskGranted
                            ? "已授权。用于扫描废纸篓、邮件、Safari 等受保护目录。"
                            : "未授权。废纸篓、邮件、Safari 等受保护目录无法扫描。"
                    ) {
                        Text(model.diskGranted ? "已授权" : "未授权")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((model.diskGranted ? Palette.accent : Palette.caution).opacity(0.15), in: Capsule())
                            .foregroundStyle(model.diskGranted ? Palette.accent : Palette.caution)
                    }
                    Divider().padding(.leading, 16)
                    HStack {
                        Spacer()
                        Button("重新检测") { model.refreshDiskAccess() }
                        Button("打开系统设置") { DiskAccess.openSettings() }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    Divider()
                    row(
                        title: "清理方式",
                        subtitle: "所有清理、卸载和隐私清理结果都移入废纸篓，第一版不提供直接删除。"
                    ) {
                        Text("移入废纸篓")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    Divider()
                    row(
                        title: "允许「柠檬」打开青零",
                        subtitle: "通过 qingling:// 链接打开深度清理。青零不显示任何监控数据。"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.allowExternalOpen },
                            set: { model.setAllowExternalOpen($0) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(Palette.accent)
                    }
                }
            }
            Card {
                VStack(spacing: 0) {
                    row(
                        title: "版本更新",
                        subtitle: "当前版本 \(model.versionText) · 对照 GitHub Releases 检查，不常驻后台。"
                    ) {
                        Button(model.checkingUpdate ? "正在检查…" : "检查更新") { model.checkForUpdates() }
                            .disabled(model.checkingUpdate)
                    }
                    if model.updateURL != nil || model.updateMessage != "尚未检查" {
                        HStack {
                            Text(model.updateMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if let url = model.updateURL {
                                Button("查看发布说明") { NSWorkspace.shared.open(url) }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }
                    Divider()
                    row(
                        title: "启动时检查更新",
                        subtitle: "每天最多一次，默认关闭。"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.autoUpdate },
                            set: { model.setAutoUpdate($0) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(Palette.accent)
                    }
                    Divider()
                    row(
                        title: "导出诊断日志",
                        subtitle: "把青零自己的运行日志保存到本地文件，不上传。"
                    ) {
                        Button("导出…") { model.exportLog() }
                    }
                }
            }
            Spacer()
            Text("青零 \(model.versionText) · io.github.xiangruo2026.qingling · 基于 GPL 开源的 Lemon 清理规则重新设计")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.refreshDiskAccess() }
    }

    private func row<Trailing: View>(title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
