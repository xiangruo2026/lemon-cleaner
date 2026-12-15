import Foundation

enum MonitorStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case list
    case ring
    case segments

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: "简洁列表"
        case .ring: "圆环"
        case .segments: "分段条"
        }
    }

    static let preferred = MonitorStyle.segments
}

struct MetricsSnapshot: Codable, Equatable, Sendable {
    var cpuPercent: Double?
    var temperatureC: Double?
    var fanRPM: Double?
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var diskFree: UInt64
    var diskTotal: UInt64
    var netDown: Double
    var netUp: Double
    var steady: Bool?
    var sensorReady: Bool
    var cpuHistory: [Double]
    var style: String
    var updated: Date

    var monitorStyle: MonitorStyle {
        MonitorStyle(rawValue: style) ?? .preferred
    }

    var memoryFraction: Double {
        guard memoryTotal > 0 else { return 0 }
        return min(1, Double(memoryUsed) / Double(memoryTotal))
    }

    var diskUsedFraction: Double {
        guard diskTotal > 0 else { return 0 }
        let used = diskTotal > diskFree ? diskTotal - diskFree : 0
        return min(1, Double(used) / Double(diskTotal))
    }

    var cpuFraction: Double {
        min(1, max(0, (cpuPercent ?? 0) / 100))
    }

    var tempFraction: Double {
        min(1, max(0, (temperatureC ?? 0) / 100))
    }

    var steadyText: String {
        switch steady {
        case true: "近 1 分钟平稳"
        case false: "近 1 分钟波动"
        case nil: "采样中"
        }
    }

    var sensorCaption: String {
        if !sensorReady { return "未能读取 SMC" }
        return Format.rpmCaption(fanRPM)
    }

    static let empty = MetricsSnapshot(
        cpuPercent: nil,
        temperatureC: nil,
        fanRPM: nil,
        memoryUsed: 0,
        memoryTotal: 0,
        diskFree: 0,
        diskTotal: 0,
        netDown: 0,
        netUp: 0,
        steady: nil,
        sensorReady: true,
        cpuHistory: [],
        style: MonitorStyle.preferred.rawValue,
        updated: .distantPast
    )

    /// Gallery-only illustration. Live timelines never persist these numbers.
    static let placeholder = MetricsSnapshot(
        cpuPercent: 18,
        temperatureC: 46,
        fanRPM: 1280,
        memoryUsed: 17 * 1_073_741_824,
        memoryTotal: 32 * 1_073_741_824,
        diskFree: 312_000_000_000,
        diskTotal: 538_000_000_000,
        netDown: 2_400_000,
        netUp: 100_000,
        steady: true,
        sensorReady: true,
        cpuHistory: [11, 13, 12, 15, 14, 16, 18, 17, 18, 16, 18],
        style: MonitorStyle.preferred.rawValue,
        updated: Date()
    )
}

enum PrefKey {
    static let style = "style"
    static let transparency = "transparency"
    static let refreshSeconds = "refreshSeconds"
    static let autoUpdate = "autoUpdateCheck"
    static let lastUpdateCheck = "lastUpdateCheckAt"
}

enum Prefs {
    /// Bundle preference domain. The process is unsandboxed, so this is
    /// ~/Library/Preferences/io.github.xiangruo2026.ningmeng.plist.
    static var store: UserDefaults { .standard }
}

enum NingmengNotify {
    static let releaseMemory = "io.github.xiangruo2026.ningmeng.release"
}

enum AppGroup {
    static let id = "group.io.github.xiangruo2026.ningmeng"
}
