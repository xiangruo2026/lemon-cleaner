import AppKit
import Foundation

enum DiskAccess {
    static func isGranted() -> Bool {
        if canRead("/Library/Application Support/com.apple.TCC/TCC.db") {
            return true
        }
        let home = NSHomeDirectory()
        let probes = [
            home + "/Library/Safari/History.db",
            home + "/Library/Containers/com.apple.Safari/Data/Library/Safari/History.db",
            home + "/Library/Mail",
        ]
        for path in probes where FileManager.default.fileExists(atPath: path) {
            if canRead(path) { return true }
        }
        return false
    }

    static func openSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles",
        ]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }

    private static func canRead(_ path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        let data = handle.readData(ofLength: 1)
        return !data.isEmpty || FileManager.default.fileExists(atPath: path)
    }
}

enum VolumeStats {
    struct Snapshot: Sendable {
        var name: String
        var available: UInt64
        var total: UInt64
    }

    static func home() -> Snapshot {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeTotalCapacityKey,
        ]
        let values = try? home.resourceValues(forKeys: keys)
        let available = Format.capacity(
            important: values?.volumeAvailableCapacityForImportantUsage,
            fallback: values?.volumeAvailableCapacity
        )
        let total = UInt64(max(0, values?.volumeTotalCapacity ?? 0))
        let name = values?.volumeName ?? "Macintosh HD"
        return Snapshot(name: name, available: available, total: total)
    }
}
