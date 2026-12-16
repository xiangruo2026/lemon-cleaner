import Foundation

enum SnapshotStore {
    private static let suiteKey = "snapshot.json"
    private static let fileName = "snapshot.json"
    private static let supportFolder = "io.github.xiangruo2026.ningmeng"
    private static let widgetSupportFolder = "Ningmeng"
    private static let widgetBundleId = "io.github.xiangruo2026.ningmeng.widget"

    /// Locations the host may write. App Groups need a registered team; ad-hoc
    /// builds often get a container URL that is not writable, so we also mirror
    /// into Application Support and into the widget's own container (the host is
    /// unsandboxed; the sandboxed widget can read its container).
    static func candidateDirectories() -> [URL] {
        var dirs: [URL] = []
        let fm = FileManager.default

        if let container = fm.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) {
            dirs.append(container)
        }

        if let support = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            dirs.append(support.appendingPathComponent(supportFolder, isDirectory: true))
        }

        // Real home, not the sandboxed home — host writes here for the widget.
        let widgetSupport = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent(widgetBundleId, isDirectory: true)
            .appendingPathComponent("Data/Library/Application Support", isDirectory: true)
            .appendingPathComponent(widgetSupportFolder, isDirectory: true)
        dirs.append(widgetSupport)

        return dirs
    }

    static func directory() -> URL? {
        let fm = FileManager.default
        for dir in candidateDirectories() {
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                // Probe writability: App Group can exist yet refuse writes under ad-hoc signing.
                let probe = dir.appendingPathComponent(".nm-write-probe")
                if fm.createFile(atPath: probe.path, contents: Data([1]), attributes: nil) {
                    try? fm.removeItem(at: probe)
                    return dir
                }
            } catch {
                continue
            }
        }
        return nil
    }

    static func fileURL() -> URL? {
        directory()?.appendingPathComponent(fileName)
    }

    private static var suite: UserDefaults? {
        UserDefaults(suiteName: AppGroup.id)
    }

    static func save(_ snapshot: MetricsSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        let fm = FileManager.default
        for dir in candidateDirectories() {
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let url = dir.appendingPathComponent(fileName)
                try data.write(to: url, options: .atomic)
            } catch {
                continue
            }
        }
        suite?.set(data, forKey: suiteKey)

        // Widget-side Application Support when the process IS the widget (sandboxed home).
        if let support = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            let dir = support.appendingPathComponent(widgetSupportFolder, isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: dir.appendingPathComponent(fileName), options: .atomic)
        }
    }

    static func load() -> MetricsSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let fm = FileManager.default

        var urls: [URL] = candidateDirectories().map { $0.appendingPathComponent(fileName) }
        if let support = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) {
            urls.append(
                support
                    .appendingPathComponent(widgetSupportFolder, isDirectory: true)
                    .appendingPathComponent(fileName)
            )
            urls.append(
                support
                    .appendingPathComponent(supportFolder, isDirectory: true)
                    .appendingPathComponent(fileName)
            )
        }

        for url in urls {
            if let data = try? Data(contentsOf: url),
               let snap = try? decoder.decode(MetricsSnapshot.self, from: data) {
                return snap
            }
        }
        if let data = suite?.data(forKey: suiteKey),
           let snap = try? decoder.decode(MetricsSnapshot.self, from: data) {
            return snap
        }
        return nil
    }

    static func requestRelease() {
        guard let dir = directory() else { return }
        try? Data([1]).write(to: dir.appendingPathComponent("release.request"), options: .atomic)
    }

    static func takeReleaseRequest() -> Bool {
        guard let dir = directory() else { return false }
        let url = dir.appendingPathComponent("release.request")
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        try? FileManager.default.removeItem(at: url)
        return true
    }
}
