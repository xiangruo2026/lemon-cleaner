import Foundation

struct JunkHit: Sendable {
    var path: String
    var bytes: UInt64
}

/// Conservative junk: immediate children of the user's Caches and Logs.
/// Items are measured here and later moved to the Trash, never shredded.
enum JunkScanner {
    static func scan(stopped: @escaping () -> Bool) -> [JunkHit] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let caches = home.appendingPathComponent("Library/Caches", isDirectory: true)
        let logs = home.appendingPathComponent("Library/Logs", isDirectory: true)
        var hits: [JunkHit] = []
        hits.append(contentsOf: children(of: caches, logs: false, stopped: stopped))
        if stopped() { return [] }
        hits.append(contentsOf: children(of: logs, logs: true, stopped: stopped))
        return hits
    }

    static func trash(_ paths: [String]) -> Int {
        var moved = 0
        for path in paths {
            let url = URL(fileURLWithPath: path)
            guard isSafe(url) else { continue }
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                moved += 1
            } catch {
                continue
            }
        }
        return moved
    }

    private static func children(of root: URL, logs: Bool, stopped: () -> Bool) -> [JunkHit] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else {
            return []
        }
        var hits: [JunkHit] = []
        for url in items {
            if stopped() { return [] }
            let name = url.lastPathComponent
            if name == ".DS_Store" || shouldSkip(name, logs: logs) { continue }
            guard isSafe(url) else { continue }
            let bytes = byteSize(of: url, stopped: stopped)
            if bytes > 0 {
                hits.append(JunkHit(path: url.path, bytes: bytes))
            }
        }
        return hits
    }

    private static func shouldSkip(_ name: String, logs: Bool) -> Bool {
        let lower = name.lowercased()
        if lower.contains("ningmeng") || lower.contains("keychain") || lower.contains("password") {
            return true
        }
        if logs { return false }
        let banned = [
            "authkit", "account", "cloudkit", "identity", "homed", "passd",
            "protectedcloud", "nsurlsessiond", "appleaccount", "amsaccount",
            "familycircle", "icloud", "security", "akd", "avatars", "bird",
        ]
        return banned.contains { lower.contains($0) }
    }

    static func isSafe(_ url: URL) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        let caches = home + "/Library/Caches/"
        let logs = home + "/Library/Logs/"
        return path.hasPrefix(caches) || path.hasPrefix(logs)
    }

    private static func byteSize(of url: URL, stopped: () -> Bool) -> UInt64 {
        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        if values?.isSymbolicLink == true { return 0 }
        if values?.isRegularFile == true {
            return UInt64(max(0, values?.fileSize ?? 0))
        }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return 0
        }
        var total: UInt64 = 0
        var seen = 0
        for case let item as URL in enumerator {
            seen += 1
            if seen % 64 == 0, stopped() { return 0 }
            guard let info = try? item.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]) else {
                continue
            }
            if info.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if info.isRegularFile == true {
                total += UInt64(max(0, info.fileSize ?? 0))
            }
        }
        return total
    }
}
