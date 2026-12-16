import SwiftUI

struct SpacePage: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "磁盘空间分析",
                subtitle: header
            ) {
                HStack(spacing: 8) {
                    Picker("宗卷", selection: Binding(
                        get: { model.space.volumeID },
                        set: { model.space.chooseVolume($0) }
                    )) {
                        ForEach(model.space.volumes) { volume in
                            Text(volume.name).tag(volume.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 160)
                    SecondaryButton(title: "重新扫描") { model.space.rescan() }
                        .disabled(model.space.scanning)
                }
            }
            AccessBanner(model: model)
            breadcrumb
            ZStack {
                treemap
                if model.space.scanning {
                    Text(model.space.scanLabel.isEmpty ? "正在计算大小…" : "正在计算 \(model.space.scanLabel)")
                        .font(.system(size: 13))
                        .padding(8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Text("选中后可「在访达中显示」。需要删除时请在访达中操作，保证可以找回。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                if let selected = model.space.selected, !selected.synthetic {
                    Text("\(selected.title) · \(Format.bytes(selected.bytes))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                PrimaryButton(title: "在访达中显示", enabled: model.space.selected?.synthetic == false) {
                    model.space.revealSelection()
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.space.scanIfNeeded() }
    }

    private var header: String {
        let volume = model.space.volume
        let name = volume?.name ?? model.disk.name
        let available = volume?.available ?? model.disk.available
        let total = volume?.total ?? model.disk.total
        return "\(name) · 可用 \(Format.ringAvailable(available)) / \(Format.ringTotal(total)) · 只读查看，不在这里删除文件"
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.space.crumbs.enumerated()), id: \.element.id) { index, crumb in
                if index > 0 {
                    Text("›").foregroundStyle(.secondary)
                }
                Button(crumb.title) { model.space.openCrumb(crumb) }
                    .buttonStyle(.plain)
                    .foregroundStyle(index == model.space.crumbs.count - 1 ? Color.primary : Palette.accent)
            }
            Spacer()
        }
        .font(.system(size: 13))
    }

    private var treemap: some View {
        GeometryReader { proxy in
            let frames = Treemap.frames(
                model.space.nodes.map { Treemap.Input(id: $0.id, value: Double($0.bytes)) },
                in: CGRect(origin: .zero, size: proxy.size)
            )
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(Array(model.space.nodes.enumerated()), id: \.element.id) { index, node in
                    if let frame = frames[node.id] {
                        tile(node, index: index, selected: model.space.selectedID == node.id)
                            .frame(width: frame.width, height: frame.height)
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func tile(_ node: SpaceNode, index: Int, selected: Bool) -> some View {
        let color = Palette.tiles[index % Palette.tiles.count]
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(node.title)
                    .font(.system(size: 14, weight: .semibold))
                if !node.subtitle.isEmpty {
                    Text(node.subtitle)
                        .font(.system(size: 11))
                        .opacity(0.85)
                }
                Text(Format.bytes(node.bytes))
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.white)
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white, lineWidth: selected ? 2 : 0)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture { model.space.selectedID = node.id }
        .onTapGesture(count: 2) { model.space.open(node) }
    }
}
