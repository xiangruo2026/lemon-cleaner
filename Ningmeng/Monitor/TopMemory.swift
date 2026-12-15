import AppKit
import Darwin
import SwiftUI

struct MemoryApp: Identifiable {
    let pid: Int32
    let name: String
    let bytes: UInt64

    var id: Int32 { pid }

    var letter: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    var tint: Color {
        let colors: [Color] = [
            Palette.blue,
            Color(red: 0.86, green: 0.28, blue: 0.27),
            Color(red: 0.13, green: 0.14, blue: 0.16),
            Palette.green,
            Palette.memTeal,
            Palette.purple,
        ]
        let hash = name.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return colors[abs(hash) % colors.count]
    }
}

enum TopMemory {
    private static let hidden: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "sysmond", "Ningmeng",
    ]

    @MainActor
    static func names(for usages: [PidUsage]) -> [MemoryApp] {
        var bundled: [MemoryApp] = []
        var others: [MemoryApp] = []
        for usage in usages {
            let running = NSRunningApplication(processIdentifier: usage.pid)
            let name = displayName(running: running, pid: usage.pid)
            guard !name.isEmpty, !hidden.contains(name) else { continue }
            let app = MemoryApp(pid: usage.pid, name: name, bytes: usage.bytes)
            if running?.bundleURL != nil {
                bundled.append(app)
            } else {
                others.append(app)
            }
        }
        let pool = bundled.count >= 3 ? bundled : (bundled + others)
        return Array(pool.sorted { $0.bytes > $1.bytes }.prefix(5))
    }

    private static func displayName(running: NSRunningApplication?, pid: pid_t) -> String {
        if let name = running?.localizedName, !name.isEmpty {
            return name
        }
        if let url = running?.bundleURL {
            return url.deletingPathExtension().lastPathComponent
        }
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return URL(fileURLWithPath: String(cString: buffer)).deletingPathExtension().lastPathComponent
    }
}
