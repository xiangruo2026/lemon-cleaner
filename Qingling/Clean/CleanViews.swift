import SwiftUI

struct CleanPage: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch model.clean.phase {
            case .home, .scanning:
                home
            case .results, .cleaning:
                results
            case .done:
                done
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "垃圾清理", subtitle: "扫描系统、应用和上网产生的缓存与日志。清理的文件一律移入废纸篓，清空废纸篓前都可以找回。") { EmptyView() }
            AccessBanner(model: model)
            HStack(alignment: .center, spacing: 48) {
                DiskRing(available: model.disk.available, total: model.disk.total)
                    .padding(.leading, 24)
                VStack(alignment: .leading, spacing: 14) {
                    Text(model.clean.phase == .scanning ? "正在扫描" : "准备好了，开始扫描")
                        .font(.system(size: 22, weight: .semibold))
                    Text(model.clean.phase == .scanning
                         ? "正在查看\(model.clean.scanLabel)。已统计 \(Format.count(model.clean.fileCount)) 个文件。"
                         : "只在你点击时扫描，不做后台定时扫描。没有「完全磁盘访问权限」时会提示前往授权，仍可扫描用户目录下的缓存。")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !model.clean.error.isEmpty {
                        Text(model.clean.error)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.caution)
                    }
                    HStack(spacing: 8) {
                        ForEach(["系统垃圾", "开发工具", "上网垃圾", "应用垃圾"], id: \.self) { name in
                            Text(name)
                                .font(.system(size: 12))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.primary.opacity(0.05), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 12) {
                        if model.clean.phase == .scanning {
                            SecondaryButton(title: "取消扫描") { model.clean.cancelScan() }
                        } else {
                            PrimaryButton(title: "开始扫描") { model.clean.scan() }
                        }
                    }
                    Text(model.lastCleanText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(
                title: "发现可清理垃圾 \(Format.bytes(model.clean.totalBytes))",
                subtitle: "已选择 \(Format.bytes(model.clean.selectedBytes)) · 扫描 \(Format.count(model.clean.fileCount)) 个文件，用时 \(Format.duration(model.clean.elapsed)) · 标有「谨慎」的项目默认不勾选"
            ) {
                SecondaryButton(title: "重新扫描") { model.clean.scan() }
                    .disabled(model.clean.phase == .cleaning)
            }
            .onAppear { }
            titleAccent
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.clean.groups) { group in
                        groupCard(group)
                    }
                }
            }
            HStack {
                Text("清理方式：移入废纸篓。空间要在清空废纸篓后才会真正释放。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                SecondaryButton(title: model.clean.selectedCount == 0 ? "已全部取消" : "全不选") {
                    model.clean.clearSelection()
                }
                .disabled(model.clean.phase == .cleaning || model.clean.selectedCount == 0)
                PrimaryButton(
                    title: model.clean.phase == .cleaning ? "正在移入废纸篓…" : "清理已选 \(Format.bytes(model.clean.selectedBytes))",
                    enabled: model.clean.phase != .cleaning && model.clean.selectedBytes > 0
                ) {
                    model.clean.clean()
                }
            }
        }
    }

    private var titleAccent: some View {
        EmptyView()
    }

    private func groupCard(_ group: CleanGroup) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { model.clean.toggleExpandedGroup(group.id) } label: {
                    Image(systemName: group.expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                }
                .buttonStyle(.plain)
                Button { model.clean.toggleGroup(group.id) } label: {
                    CheckBox(mark: model.clean.groupMark(group), enabled: model.clean.groupMark(group) != .none)
                }
                .buttonStyle(.plain)
                Text(group.title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(group.bytes > 0 ? Format.bytes(group.bytes) : "—")
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if group.expanded {
                Divider().padding(.leading, 36)
                ForEach(group.items) { item in
                    itemRow(item)
                    if item.expanded {
                        ForEach(item.details) { detail in
                            HStack {
                                Text(Format.tilde(detail.path))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text(Format.bytes(detail.bytes))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.leading, 78)
                            .padding(.trailing, 16)
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func itemRow(_ item: CleanItem) -> some View {
        HStack(spacing: 8) {
            Button { model.clean.toggleExpandedItem(item.id) } label: {
                Image(systemName: item.details.count > 1 ? (item.expanded ? "chevron.down" : "chevron.right") : "")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
            }
            .buttonStyle(.plain)
            .disabled(item.details.count < 2)
            Button { model.clean.toggleItem(item.id) } label: {
                CheckBox(mark: item.selected ? .on : .off, enabled: item.enabled)
            }
            .buttonStyle(.plain)
            .disabled(!item.enabled)
            Text(item.title)
                .font(.system(size: 13))
            if item.policy == .recommend {
                Pill(text: "推荐")
            } else if item.policy == .caution {
                Pill(text: "谨慎", caution: true)
            }
            Text(pathLine(item))
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(item.bytes > 0 ? Format.bytes(item.bytes) : "—")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    private func pathLine(_ item: CleanItem) -> String {
        if !item.enabled, !item.note.isEmpty {
            return item.displayPath + "（" + item.note + "）"
        }
        return item.displayPath
    }

    private var done: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(Palette.accent)
            Text("已移入废纸篓 \(Format.bytes(model.clean.outcome.movedBytes))")
                .font(.system(size: 24, weight: .semibold))
            Text("共 \(model.clean.outcome.movedCount) 项。空间要在清空废纸篓后才会真正释放。")
                .foregroundStyle(.secondary)
            if !model.clean.outcome.skipped.isEmpty {
                Text("跳过 \(model.clean.outcome.skipped.count) 项（正在使用、没有权限，或路径不允许）。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                SecondaryButton(title: "在访达中打开废纸篓") { model.openTrash() }
                PrimaryButton(title: "完成") {
                    model.clean.backHome()
                    model.refreshDisk()
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PermissionCard: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 16) {
            Image("Logo")
                .resizable()
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("需要「完全磁盘访问权限」")
                .font(.system(size: 18, weight: .semibold))
            Text("没有这个权限时，废纸篓、邮件附件、Safari 缓存等受系统保护的位置无法扫描。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 6) {
                Text("1. 打开「系统设置 › 隐私与安全性 › 完全磁盘访问权限」")
                Text("2. 打开「青零」的开关")
                HStack(spacing: 0) {
                    Text("3. 回到青零，点击")
                    Button("「重新检测」") { model.refreshDiskAccess() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.accent)
                }
            }
            .font(.system(size: 13))
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                Button("暂不授权，继续扫描") { model.skipDiskAccess() }
                    .buttonStyle(.bordered)
                Button("打开系统设置") { DiskAccess.openSettings() }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accent)
            }
            Text("青零不会要求管理员密码，也不会安装后台守护进程。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(maxWidth: 460)
        .background(Palette.card(scheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Palette.stroke(scheme), lineWidth: 1)
        )
        .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.12), radius: 24, y: 10)
    }
}
