import Foundation

struct RuleFile: Decodable {
    var groups: [RuleGroupDTO]
}

struct RuleGroupDTO: Decodable {
    var id: String
    var title: String
    var items: [RuleItemDTO]
}

struct RuleItemDTO: Decodable {
    var id: String
    var title: String
    var policy: String
    var displayPath: String
    var roots: [String]
    var mode: String
    var onlySuffix: String?
    var note: String?
}

enum CleanScanner {
    static func scan(stopped: @escaping () -> Bool, counter: ScanCounter) -> CleanReport {
        guard let file = loadRules() else {
            return CleanReport(groups: [], files: 0, error: "没有找到清理规则")
        }
        let expanded = file.groups.map { group in
            group.items.map { item in (item, expand(item.roots)) }
        }
        let appPaths = discoverAppCachePaths(stopped: stopped)
        var groups: [CleanGroup] = []
        for (index, group) in file.groups.enumerated() {
            if stopped() { break }
            var items: [CleanItem] = []
            for (item, roots) in expanded[index] {
                if stopped() { break }
                counter.setLabel(item.title)
                let others = otherRoots(expanded: expanded, appPaths: appPaths, except: item.id)
                if let built = scanItem(item, roots: roots, covered: others, counter: counter, stopped: stopped) {
                    items.append(built)
                }
            }
            if group.id == "system", let languages = scanLanguages(counter: counter, stopped: stopped) {
                items.append(languages)
            }
            if !items.isEmpty {
                groups.append(CleanGroup(id: group.id, title: group.title, items: items))
            }
        }
        let appItems = scanApps(paths: appPaths, counter: counter, stopped: stopped)
        if !appItems.isEmpty {
            groups.append(CleanGroup(id: "apps", title: "应用垃圾", items: appItems))
        }
        return CleanReport(groups: groups, files: counter.fileCount, error: nil)
    }

    private static func loadRules() -> RuleFile? {
        guard let url = Bundle.main.url(forResource: "clean-rules", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RuleFile.self, from: data)
    }

    private static func expand(_ roots: [String]) -> [URL] {
        roots.flatMap(expandOne)
    }

    private static func expandOne(_ raw: String) -> [URL] {
        let full = raw.replacingOccurrences(of: "~", with: NSHomeDirectory())
        let parts = full.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let star = parts.firstIndex(of: "*") else {
            return [URL(fileURLWithPath: full)]
        }
        let parent = parts.prefix(star).joined(separator: "/")
        let rest = parts.suffix(from: parts.index(after: star)).joined(separator: "/")
        let parentURL = URL(fileURLWithPath: parent.isEmpty ? "/" : parent)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: parentURL,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return children.compactMap { child in
            if FileMeasure.isSymlink(child) { return nil }
            if rest.isEmpty { return child }
            return child.appendingPathComponent(rest)
        }
    }

    private static func otherRoots(
        expanded: [[(RuleItemDTO, [URL])]],
        appPaths: [URL],
        except id: String
    ) -> [String] {
        var paths: [String] = []
        for group in expanded {
            for (item, roots) in group where item.id != id && item.mode != "admin" && item.mode != "blocked" {
                for root in roots where PathGuard.junkRootApproved(root.path) {
                    paths.append(FileMeasure.standardized(root))
                }
            }
        }
        for url in appPaths {
            paths.append(FileMeasure.standardized(url))
        }
        return paths
    }

    private static func covered(_ url: URL, roots: [String]) -> Bool {
        let path = FileMeasure.standardized(url)
        for root in roots {
            if path == root || path.hasPrefix(root + "/") || root.hasPrefix(path + "/") {
                return true
            }
        }
        return false
    }

    private static func scanItem(
        _ item: RuleItemDTO,
        roots: [URL],
        covered rootsToSkip: [String],
        counter: ScanCounter,
        stopped: () -> Bool
    ) -> CleanItem? {
        let policy = CleanPolicy(rawValue: item.policy) ?? .caution
        if item.mode == "admin" {
            return CleanItem(
                id: item.id,
                title: item.title,
                displayPath: item.displayPath,
                bytes: 0,
                policy: .admin,
                selected: false,
                enabled: false,
                note: item.note ?? "需要管理员权限，本次跳过",
                targets: [],
                details: []
            )
        }
        var targets: [(URL, UInt64)] = []
        var sawExisting = false
        for root in roots {
            if stopped() { break }
            if item.mode != "blocked", !PathGuard.junkRootApproved(root.path) { continue }
            if !FileMeasure.exists(root) || FileMeasure.isSymlink(root) { continue }
            sawExisting = true
            switch item.mode {
            case "blocked":
                let size = FileMeasure.byteSize(of: root, counter: counter, stopped: stopped)
                targets.append((root, size))
            case "item":
                let size = FileMeasure.byteSize(of: root, counter: counter, stopped: stopped)
                if size > 0, PathGuard.allows(root.path, purpose: .junk) {
                    targets.append((root, size))
                }
            case "search":
                let suffix = item.onlySuffix ?? ""
                for match in searchFiles(root: root, suffix: suffix, counter: counter, stopped: stopped) {
                    if PathGuard.allows(match.0.path, purpose: .junk) {
                        targets.append(match)
                    }
                }
            default:
                for child in immediateChildren(root) {
                    if stopped() { break }
                    if skipGeneric(child, rule: item.id) { continue }
                    if covered(child, roots: rootsToSkip) { continue }
                    if !PathGuard.allows(child.path, purpose: .junk) { continue }
                    let size = FileMeasure.byteSize(of: child, counter: counter, stopped: stopped)
                    if size > 0 { targets.append((child, size)) }
                }
            }
        }
        if item.mode == "blocked" {
            guard sawExisting else { return nil }
            let bytes = targets.reduce(UInt64(0)) { $0 + $1.1 }
            return CleanItem(
                id: item.id,
                title: item.title,
                displayPath: item.displayPath,
                bytes: bytes,
                policy: .caution,
                selected: false,
                enabled: false,
                note: item.note ?? "青零不会直接清空废纸篓",
                targets: [],
                details: []
            )
        }
        let bytes = targets.reduce(UInt64(0)) { $0 + $1.1 }
        if bytes == 0 { return nil }
        let enabled = policy != .admin
        return CleanItem(
            id: item.id,
            title: item.title,
            displayPath: item.displayPath,
            bytes: bytes,
            policy: policy,
            selected: policy == .recommend && enabled,
            enabled: enabled,
            note: item.note ?? "",
            targets: targets.map { $0.0.path },
            details: details(from: targets)
        )
    }

    private static func skipGeneric(_ url: URL, rule id: String) -> Bool {
        guard id == "user-cache" || id == "user-log" else { return false }
        let lower = url.lastPathComponent.lowercased()
        if lower == ".ds_store" || lower.hasPrefix(".") { return true }
        let banned = [
            "keychain", "password", "ningmeng", "qingling",
            "authkit", "account", "cloudkit", "identity", "homed", "passd",
            "protectedcloud", "nsurlsessiond", "appleaccount", "amsaccount",
            "familycircle", "icloud", "security", "akd", "avatars", "bird",
            "xinwechat", "qqbrowser", "1password",
        ]
        return banned.contains { lower.contains($0) }
    }

    private static func immediateChildren(_ root: URL) -> [URL] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else { return [] }
        return items.filter { !FileMeasure.isSymlink($0) }
    }

    private static func searchFiles(
        root: URL,
        suffix: String,
        counter: ScanCounter,
        stopped: () -> Bool
    ) -> [(URL, UInt64)] {
        guard FileMeasure.isDirectory(root), !suffix.isEmpty else { return [] }
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else { return [] }
        let base = root.standardizedFileURL.pathComponents.count
        var found: [(URL, UInt64)] = []
        let needle = suffix.lowercased()
        for case let item as URL in enumerator {
            if stopped() { break }
            if item.pathComponents.count - base > 6 {
                enumerator.skipDescendants()
                continue
            }
            if FileMeasure.isSymlink(item) {
                enumerator.skipDescendants()
                continue
            }
            if item.lastPathComponent.lowercased().hasSuffix(needle) {
                let size = FileMeasure.byteSize(of: item, counter: counter, stopped: stopped)
                if size > 0 { found.append((item, size)) }
                enumerator.skipDescendants()
            }
        }
        return found
    }

    private static func details(from targets: [(URL, UInt64)]) -> [CleanDetail] {
        targets.sorted { $0.1 > $1.1 }.prefix(40).map {
            CleanDetail(path: $0.0.path, bytes: $0.1)
        }
    }

    private static func scanLanguages(counter: ScanCounter, stopped: () -> Bool) -> CleanItem? {
        counter.setLabel("无用语言文件")
        var targets: [(URL, UInt64)] = []
        for app in collectApps() {
            if stopped() { break }
            let resources = app.appendingPathComponent("Contents/Resources")
            for child in immediateChildren(resources) where child.pathExtension == "lproj" {
                if !PathGuard.allows(child.path, purpose: .language) { continue }
                let size = FileMeasure.byteSize(of: child, counter: counter, stopped: stopped)
                if size > 0 { targets.append((child, size)) }
            }
        }
        let bytes = targets.reduce(UInt64(0)) { $0 + $1.1 }
        guard bytes > 0 else { return nil }
        return CleanItem(
            id: "languages",
            title: "无用语言文件",
            displayPath: "/Applications",
            bytes: bytes,
            policy: .caution,
            selected: false,
            enabled: true,
            note: "会改动应用程序包，可能影响签名",
            targets: targets.map { $0.0.path },
            details: details(from: targets),
            purpose: .language
        )
    }

    private static func discoverAppCachePaths(stopped: () -> Bool) -> [URL] {
        var paths: [URL] = []
        let dedicated: Set<String> = [
            "com.apple.dt.Xcode",
            "com.bohemiancoding.sketch3",
            "com.apple.Safari",
            "com.google.Chrome",
            "com.microsoft.edgemac",
            "org.mozilla.firefox",
            "com.operasoftware.Opera",
            "com.apple.mail",
            "io.github.xiangruo2026.qingling",
        ]
        for app in collectApps() {
            if stopped() { break }
            guard let info = bundleInfo(app) else { continue }
            let bundleID = (info["CFBundleIdentifier"] as? String) ?? ""
            if bundleID.hasPrefix("com.apple.") || dedicated.contains(bundleID) { continue }
            if bundleID.lowercased().contains("qingling") { continue }
            for name in matchNames(info: info, bundleID: bundleID) {
                for folder in ["Library/Caches/", "Library/Logs/"] {
                    let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(folder + name)
                    if FileMeasure.isSymlink(url) || !FileMeasure.isDirectory(url) { continue }
                    if !PathGuard.allows(url.path, purpose: .junk) { continue }
                    paths.append(url)
                }
            }
        }
        return unique(paths)
    }

    private static func scanApps(paths: [URL], counter: ScanCounter, stopped: () -> Bool) -> [CleanItem] {
        var items: [CleanItem] = []
        let apps = collectApps()
        var seen = Set<String>()
        for app in apps {
            if stopped() { break }
            guard let info = bundleInfo(app) else { continue }
            let bundleID = (info["CFBundleIdentifier"] as? String) ?? ""
            let names = matchNames(info: info, bundleID: bundleID)
            var targets: [(URL, UInt64)] = []
            for name in names {
                for url in paths where url.lastPathComponent == name {
                    let key = FileMeasure.standardized(url)
                    if seen.contains(key) { continue }
                    seen.insert(key)
                    counter.setLabel(displayName(info: info, app: app))
                    let size = FileMeasure.byteSize(of: url, counter: counter, stopped: stopped)
                    if size > 0 { targets.append((url, size)) }
                }
            }
            let bytes = targets.reduce(UInt64(0)) { $0 + $1.1 }
            guard bytes > 0 else { continue }
            let title = displayName(info: info, app: app)
            items.append(CleanItem(
                id: "app-" + (bundleID.isEmpty ? title : bundleID),
                title: title,
                displayPath: Format.tilde(targets.max(by: { $0.1 < $1.1 })?.0.path ?? ""),
                bytes: bytes,
                policy: .recommend,
                selected: true,
                enabled: true,
                note: "",
                targets: targets.map { $0.0.path },
                details: details(from: targets)
            ))
        }
        return items.sorted { $0.bytes > $1.bytes }
    }

    private static func collectApps() -> [URL] {
        var result: [URL] = []
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications"),
        ]
        for root in roots { walkApps(root, depth: 0, into: &result) }
        return result
    }

    private static func walkApps(_ dir: URL, depth: Int, into result: inout [URL]) {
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
                walkApps(item, depth: 1, into: &result)
            }
        }
    }

    private static func bundleInfo(_ app: URL) -> [String: Any]? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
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

    private static func displayName(info: [String: Any], app: URL) -> String {
        let keys = ["CFBundleDisplayName", "CFBundleName"]
        for key in keys {
            if let value = info[key] as? String, !value.isEmpty { return value }
        }
        return app.deletingPathExtension().lastPathComponent
    }

    private static func unique(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        var result: [URL] = []
        for url in urls {
            let key = FileMeasure.standardized(url)
            if seen.insert(key).inserted { result.append(url) }
        }
        return result
    }
}
