import Foundation

enum LeftoverKind: String, Sendable {
    case app
    case support
    case cache
    case preferences
    case logs
    case other
    case daemon

    var title: String {
        switch self {
        case .app: "应用程序本体"
        case .support: "支持文件"
        case .cache: "缓存文件"
        case .preferences: "设置文件"
        case .logs: "程序日志"
        case .other: "其他文件"
        case .daemon: "守护进程 / 内核扩展"
        }
    }
}

struct Leftover: Identifiable, Sendable {
    var id: String { path }
    var path: String
    var bytes: UInt64
    var kind: LeftoverKind
    var selected: Bool
    var enabled: Bool
    var note: String
}

struct InstalledApp: Identifiable, Sendable {
    var id: String
    var name: String
    var bundleID: String
    var path: String
    var version: String
    var lastUsed: Date?
    var bundleBytes: UInt64
    var leftovers: [Leftover]

    var selectedBytes: UInt64 {
        leftovers.filter { $0.enabled && $0.selected }.reduce(0) { $0 + $1.bytes }
    }
}
