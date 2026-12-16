import Foundation

enum SnapshotStore {
    private static let suiteKey = "snapshot.json"
    private static let fileName = "snapshot.json"
    private static let releaseName = "release.request"
    private static let supportFolder = "io.github.xiangruo2026.ningmeng"
    private static let widgetSupportFolder = "Ningmeng"
    private static let widgetBundleId = "io.github.xiangruo2026.ningmeng.widget"

    private static let cacheLock = NSLock()
    private static var cachedDirectory: URL?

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

    /// Directories that may contain release.request, including the widget's
    /// sandboxed Application Support as seen from the host.
    static func releaseDirectories() -> [URL] {
        var dirs = candidateDirectories()
        let fm = FileManager.default
        if let support = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) {
            dirs.append(support.appendingPathComponent(widgetSupportFolder, isDirectory: true))
            dirs.append(support.appendingPathComponent(supportFolder, isDirectory: true))
        }
        var seen = Set<String>()
        return dirs.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    static func directory() -> URL? {
        cacheLock.lock()
        if let cachedDirectory {
            cacheLock.unlock()
            return cachedDirectory
        }
        cacheLock.unlock()

        let fm = FileManager.default
        for dir in candidateDirectories() {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            // Check writability without creating a file. Creating and deleting a
            // probe inside a directory watched by DispatchSource retriggers the
            // watcher and spins the main thread.
            if fm.isWritableFile(atPath: dir.path) {
                cacheLock.lock()
                cachedDirectory = dir
                cacheLock.unlock()
                return dir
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
        let fm = FileManager.default
        let data = Data([1])
        for dir in releaseDirectories() {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: dir.appendingPathComponent(releaseName), options: .atomic)
        }
    }

    /// Returns true only when release.request was present. Does not write probes.
    static func takeReleaseRequest() -> Bool {
        let fm = FileManager.default
        var found = false
        for dir in releaseDirectories() {
            let url = dir.appendingPathComponent(releaseName)
            guard fm.fileExists(atPath: url.path) else { continue }
            try? fm.removeItem(at: url)
            found = true
        }
        return found
    }
}
