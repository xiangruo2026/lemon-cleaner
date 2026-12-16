import SwiftUI

enum Palette {
    static let blue = Color(red: 0.20, green: 0.47, blue: 0.95)
    static let green = Color(red: 0.18, green: 0.70, blue: 0.46)
    static let orange = Color(red: 0.95, green: 0.54, blue: 0.20)
    static let teal = Color(red: 0.16, green: 0.70, blue: 0.60)
    static let purple = Color(red: 0.45, green: 0.39, blue: 0.86)
    static let memTeal = Color(red: 0.13, green: 0.55, blue: 0.64)

    static func button(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: blue
        case .ring: teal
        case .segments: purple
        }
    }

    static func cpu(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: blue
        case .ring: teal
        case .segments: purple
        }
    }

    static func memory(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: blue
        case .ring: teal
        case .segments: memTeal
        }
    }

    static func disk(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: green
        case .ring: teal
        case .segments: orange
        }
    }

    static func temperature(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: blue
        case .ring: teal
        case .segments: green
        }
    }

    static func network(_ style: MonitorStyle) -> Color {
        orange
    }

    static func appBar(_ style: MonitorStyle) -> Color {
        switch style {
        case .list: blue
        case .ring: teal
        case .segments: blue
        }
    }
}
