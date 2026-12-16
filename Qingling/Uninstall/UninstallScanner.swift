import Foundation

enum UninstallScanner {
    private static let generic: Set<String> = [
        "code", "app", "helper", "main", "mac", "client", "agent", "service", "desktop", "application", "plugin",
    ]

    static func scan(stopped: () -> Bool, counter: ScanCounter) -> [InstalledApp] {
        var apps: [InstalledApp] = []
        for url in collectApps() {
            if stopped() { break }
            guard let app = inspect(url, counter: counter, stopped: stopped) else { continue }
            apps.append(app)
        }
        return apps.sorted { $0.bundleBytes > $1.bundleBytes }
    }

    private static func inspect(_ url: URL, counter: ScanCounter, stopped: () -> Bool) -> InstalledApp? {
        guard PathGuard.allows(url.path, purpose: .uninstallBundle) else { return nil }
        guard let info = bundleInfo(url) else { return nil }
        let bundleID = (info["CFBundleIdentifier"] as? String) ?? ""
        if bundleID.hasPrefix("com.apple.") || bundleID == "io.github.xiangruo2026.qingling" { return nil }
        if bundleID.lowercased().contains("qingling") { return nil }
        let name = displayName(info: info, app: url)
        counter.setLabel(name)
        let version = (info["CFBundleShortVersionString"] as? String) ?? ""
        let used = (try? url.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
        let bundleBytes = FileMeasure.byteSize(of: url, counter: counter, stopped: stopped)
        var leftovers: [Leftover] = [
            Leftover(
                path: url.path,
                bytes: bundleBytes,
                kind: .app,
                selected: true,
                enabled: true,
                note: ""
            ),
        ]
        let names = matchNames(info: info, bundleID: bundleID)
        leftovers.append(contentsOf: libraryMatches(names: names, bundleID: bundleID, counter: counter, stopped: stopped))
        leftovers.append(contentsOf: daemons(bundleID: bundleID, names: names))
        return InstalledApp(
            id: bundleID.isEmpty ? url.path : bundleID,
            name: name,
            bundleID: bundleID,
            path: url.path,
            version: version,
            lastUsed: used,
            bundleBytes: bundleBytes,
            leftovers: leftovers
        )
    }

    private static func libraryMatches(names: [String], bundleID: String, counter: ScanCounter, stopped: () -> Bool) -> [Leftover] {
        var result: [Leftover] = []
        let home = NSHomeDirectory()
        func add(relative: String, kind: LeftoverKind, selected: Bool, note: String) {
            if stopped() { return }
            let path = home + "/" + relative
            guard FileManager.default.fileExists(atPath: path) else { return }
            guard PathGuard.allows(path, purpose: .uninstallLeftover) else { return }
            if FileMeasure.isSymlink(URL(fileURLWithPath: path)) { return }
            let bytes = FileMeasure.byteSize(of: URL(fileURLWithPath: path), counter: counter, stopped: stopped)
            result.append(Leftover(path: path, bytes: bytes, kind: kind, selected: selected && bytes > 0, enabled: true, note: note))
        }
        for name in names {
            let specific = name == bundleID
            let loose = generic.contains(name.lowercased())
            let supportKind: LeftoverKind = (specific || !loose) ? .support : .other
            let supportSelected = supportKind == .support
            add(relative: "Library/Application Support/\(name)", kind: supportKind, selected: supportSelected, note: supportSelected ? "" : "可能被其他应用共用")
            add(relative: "Library/Caches/\(name)", kind: loose && !specific ? .other : .cache, selected: specific || !loose, note: "")
            add(relative: "Library/Logs/\(name)", kind: loose && !specific ? .other : .logs, selected: specific || !loose, note: "")
        }
        if !bundleID.isEmpty {
            add(relative: "Library/Containers/\(bundleID)", kind: .support, selected: true, note: "")
            add(relative: "Library/Saved Application State/\(bundleID).savedState", kind: .other, selected: false, note: "可能被其他应用共用")
            add(relative: "Library/HTTPStorages/\(bundleID)", kind: .other, selected: false, note: "可能被其他应用共用")
            add(relative: "Library/WebKit/\(bundleID)", kind: .other, selected: false, note: "可能被其他应用共用")
            add(relative: "Library/Application Scripts/\(bundleID)", kind: .other, selected: false, note: "可能被其他应用共用")
            result.append(contentsOf: preferenceFiles(bundleID: bundleID, counter: counter, stopped: stopped))
            result.append(contentsOf: groupContainers(bundleID: bundleID, counter: counter, stopped: stopped))
        }
        return result
    }

    private static func preferenceFiles(bundleID: String, counter: ScanCounter, stopped: () -> Bool) -> [Leftover] {
        let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Preferences")
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) else {
            return []
        }
        var result: [Leftover] = []
        for item in items where item.lastPathComponent.hasPrefix(bundleID) {
            if stopped() { break }
            if FileMeasure.isSymlink(item) { continue }
            guard PathGuard.allows(item.path, purpose: .uninstallLeftover) else { continue }
            let bytes = FileMeasure.byteSize(of: item, counter: counter, stopped: stopped)
            result.append(Leftover(path: item.path, bytes: bytes, kind: .preferences, selected: true, enabled: true, note: ""))
        }
        return result
    }

    private static func groupContainers(bundleID: String, counter: ScanCounter, stopped: () -> Bool) -> [Leftover] {
        let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Group Containers")
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        var result: [Leftover] = []
        for item in items where item.lastPathComponent.contains(bundleID) && item.lastPathComponent != bundleID {
            if stopped() { break }
            if FileMeasure.isSymlink(item) { continue }
            guard PathGuard.allows(item.path, purpose: .uninstallLeftover) else { continue }
            let bytes = FileMeasure.byteSize(of: item, counter: counter, stopped: stopped)
            if bytes == 0 { continue }
            result.append(Leftover(
                path: item.path,
                bytes: bytes,
                kind: .other,
                selected: false,
                enabled: true,
                note: "可能被其他应用共用"
            ))
        }
        return result
    }

    private static func daemons(bundleID: String, names: [String]) -> [Leftover] {
        guard !bundleID.isEmpty else { return [] }
        let dirs = [
            NSHomeDirectory() + "/Library/LaunchAgents",
            "/Library/LaunchAgents",
            "/Library/LaunchDaemons",
            "/Library/PrivilegedHelperTools",
        ]
        var result: [Leftover] = []
        for dir in dirs {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
            for name in items where name.contains(bundleID) || names.contains(where: { name.contains($0) && $0.count > 5 }) {
                let path = dir + "/" + name
                result.append(Leftover(
                    path: path,
                    bytes: 0,
                    kind: .daemon,
                    selected: false,
                    enabled: false,
                    note: "需要管理员权限，青零不处理，仅列出"
                ))
            }
        }
        return result
    }

    private static func collectApps() -> [URL] {
        var result: [URL] = []
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications"),
        ]
        for root in roots { walk(root, depth: 0, into: &result) }
        return result
    }

    private static func walk(_ dir: URL, depth: Int, into result: inout [URL]) {
        guard depth < 2, let items = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for item in items {
            if FileMeasure.isSymlink(item) { continue }
            if item.pathExtension == "app" {
                result.append(item)
            } else if depth == 0, FileMeasure.isDirectory(item) {
                walk(item, depth: 1, into: &result)
            }
        }
    }

    private static func bundleInfo(_ app: URL) -> [String: Any]? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
    }

    private static func displayName(info: [String: Any], app: URL) -> String {
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let value = info[key] as? String, !value.isEmpty { return value }
        }
        return app.deletingPathExtension().lastPathComponent
    }

    private static func matchNames(info: [String: Any], bundleID: String) -> [String] {
        var names: [String] = []
        if !bundleID.isEmpty { names.append(bundleID) }
        for key in ["CFBundleExecutable", "CFBundleName"] {
            if let value = info[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.count >= 3 { names.append(trimmed) }
            }
        }
        return Array(Set(names))
    }
}
