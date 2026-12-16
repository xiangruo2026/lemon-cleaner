import SwiftUI

enum Palette {
    static let accent = Color(red: 0.12, green: 0.62, blue: 0.55)
    static let accentDeep = Color(red: 0.05, green: 0.37, blue: 0.47)
    static let blue = Color(red: 0.24, green: 0.48, blue: 0.82)
    static let purple = Color(red: 0.49, green: 0.38, blue: 0.82)
    static let orange = Color(red: 0.90, green: 0.48, blue: 0.24)
    static let caution = Color(red: 0.78, green: 0.48, blue: 0.16)

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.07, green: 0.09, blue: 0.12)
            : Color(red: 0.965, green: 0.972, blue: 0.982)
    }

    static func sidebar(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.09, green: 0.11, blue: 0.15)
            : Color(red: 0.945, green: 0.953, blue: 0.962)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.045) : Color.white
    }

    static func stroke(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    }

    static func selection(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.12, green: 0.34, blue: 0.34)
            : Color(red: 0.84, green: 0.95, blue: 0.92)
    }

    static func row(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.015)
    }

    static let tiles: [Color] = [
        Color(red: 0.18, green: 0.45, blue: 0.78),
        Color(red: 0.28, green: 0.56, blue: 0.86),
        Color(red: 0.36, green: 0.66, blue: 0.58),
        Color(red: 0.45, green: 0.72, blue: 0.86),
        Color(red: 0.30, green: 0.62, blue: 0.50),
        Color(red: 0.52, green: 0.78, blue: 0.70),
        Color(red: 0.40, green: 0.70, blue: 0.78),
        Color(red: 0.55, green: 0.80, blue: 0.62),
    ]
}

enum AppPage: String, CaseIterable, Identifiable {
    case clean
    case space
    case privacy
    case uninstall
    case login
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clean: "垃圾清理"
        case .space: "磁盘空间分析"
        case .privacy: "隐私清理"
        case .uninstall: "应用卸载"
        case .login: "开机启动项"
        case .settings: "设置"
        }
    }

    var symbol: String {
        switch self {
        case .clean: "sparkles"
        case .space: "square.grid.2x2.fill"
        case .privacy: "hand.raised.fill"
        case .uninstall: "shippingbox.fill"
        case .login: "power"
        case .settings: "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .clean: Palette.accent
        case .space: Palette.blue
        case .privacy: Palette.purple
        case .uninstall: Palette.orange
        case .login: Palette.blue
        case .settings: Color.secondary
        }
    }

    static func from(url: URL) -> AppPage? {
        guard url.scheme?.lowercased() == "qingling" else { return nil }
        let host = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
        switch host {
        case "clean", "": return .clean
        case "space": return .space
        case "privacy": return .privacy
        case "uninstall": return .uninstall
        case "login", "startup", "loginitems": return .login
        case "settings": return .settings
        default: return nil
        }
    }
}
