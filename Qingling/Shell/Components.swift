import SwiftUI

struct PageHeader<Trailing: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing()
        }
    }
}

struct CheckBox: View {
    var mark: SelectionMark
    var enabled = true

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15))
            .foregroundStyle(tint)
    }

    private var symbol: String {
        switch mark {
        case .on: "checkmark.square.fill"
        case .mixed: "minus.square.fill"
        case .off, .none: "square"
        }
    }

    private var tint: Color {
        guard enabled else { return Color.secondary.opacity(0.35) }
        switch mark {
        case .on, .mixed: return Palette.accent
        case .off, .none: return Color.secondary.opacity(0.7)
        }
    }
}

struct Pill: View {
    var text: String
    var caution = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background((caution ? Palette.caution : Palette.accent).opacity(0.16), in: Capsule())
            .foregroundStyle(caution ? Palette.caution : Palette.accent)
    }
}

struct PrimaryButton: View {
    var title: String
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .frame(minWidth: 148)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .tint(Palette.accent)
        .disabled(!enabled)
    }
}

struct SecondaryButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
        }
        .buttonStyle(.bordered)
    }
}

struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(Palette.card(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Palette.stroke(scheme), lineWidth: 1)
            )
    }
}

struct DiskRing: View {
    var available: UInt64
    var total: UInt64

    var body: some View {
        let fraction = total > 0 ? min(1, Double(available) / Double(total)) : 0
        ZStack {
            Circle()
                .stroke(Color.gray.opacity(0.18), lineWidth: 18)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text("磁盘可用")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(Format.ringAvailable(available))
                    .font(.system(size: 28, weight: .bold))
                Text(Format.ringTotal(total))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 210, height: 210)
    }
}

struct AccessBanner: View {
    @Bindable var model: AppModel

    var body: some View {
        if !model.diskGranted && model.diskSkipped {
            HStack(spacing: 8) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                Text("未授予完全磁盘访问权限，受保护的目录会跳过。")
                Spacer()
                Button("重新检测") { model.refreshDiskAccess() }
                Button("打开系统设置") { DiskAccess.openSettings() }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(10)
            .background(Palette.caution.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
