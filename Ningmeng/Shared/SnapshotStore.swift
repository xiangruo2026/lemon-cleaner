import Foundation

enum SnapshotStore {
    static func directory() -> URL? {
        let manager = FileManager.default
        if let container = manager.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) {
            return container
        }
        let fallback = manager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers", isDirectory: true)
            .appendingPathComponent(AppGroup.id, isDirectory: true)
        do {
            try manager.createDirectory(at: fallback, withIntermediateDirectories: true)
            return fallback
        } catch {
            return nil
        }
    }

    static func fileURL() -> URL? {
        directory()?.appendingPathComponent("snapshot.json")
    }

    static func save(_ snapshot: MetricsSnapshot) {
        guard let url = fileURL() else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func load() -> MetricsSnapshot? {
        guard let url = fileURL(), let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(MetricsSnapshot.self, from: data)
    }

    static func requestRelease() {
        guard let url = directory()?.appendingPathComponent("release.request") else { return }
        try? Data([1]).write(to: url, options: .atomic)
    }

    static func takeReleaseRequest() -> Bool {
        guard let url = directory()?.appendingPathComponent("release.request") else { return false }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        try? FileManager.default.removeItem(at: url)
        return true
    }
}
