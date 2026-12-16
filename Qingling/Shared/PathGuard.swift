import Foundation

enum TrashPurpose: Sendable {
    case junk
    case language
    case uninstallBundle
    case uninstallLeftover
    case privacyArtifact
    case privacyBackup
}

enum PathGuard {
    /// 只允许移入废纸篓。调用方不得在失败后改用删除。
    static func allows(_ rawPath: String, purpose: TrashPurpose) -> Bool {
        let url = URL(fileURLWithPath: rawPath)
        if FileMeasure.isSymlink(url) { return false }
        let path = FileMeasure.standardized(url)
        if path.isEmpty || path == "/" { return false }
        if protectedExact.contains(path) { return false }
        if sensitive(path) { return false }
        switch purpose {
        case .junk:
            return junkPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
        case .language:
            return language(path)
        case .uninstallBundle:
            return bundle(path)
        case .uninstallLeftover:
            return leftover(path)
        case .privacyArtifact:
            return privacy(path)
        case .privacyBackup:
            return backupFolder(path)
        }
    }

    static func junkRootApproved(_ rawPath: String) -> Bool {
        let path = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        return junkPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func displayBlocked(reason: String) -> String { reason }

    private static var home: String {
        URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static var protectedExact: Set<String> {
        let paths = [
            "/", "/System", "/usr", "/bin", "/sbin", "/Library", "/Applications", "/Users",
            "/private", "/var", "/tmp", "/Volumes",
            home,
            home + "/Library",
            home + "/Library/Caches",
            home + "/Library/Logs",
            home + "/Library/Preferences",
            home + "/Library/Application Support",
            home + "/Library/Containers",
            home + "/Library/Developer",
            home + "/Downloads",
            home + "/Desktop",
            home + "/Documents",
            home + "/Pictures",
            home + "/Movies",
            home + "/Music",
            home + "/Public",
        ]
        return Set(paths.map { URL(fileURLWithPath: $0).standardizedFileURL.path })
    }

    private static var junkPrefixes: [String] {
        [
            home + "/Library/Caches",
            home + "/Library/Logs",
            home + "/Library/Developer",
            home + "/Library/Application Support/MobileSync/Backup",
            home + "/Library/Application Support/com.bohemiancoding.sketch3/crash.log",
            home + "/Library/Application Support/Firefox/Profiles",
            home + "/Library/iTunes",
            home + "/Library/Preferences/com.apple.LaunchServices.QuarantineEventsV2",
            home + "/Library/Containers/com.apple.mail",
            home + "/Library/Containers/com.apple.Mail",
            home + "/Pictures/iPod Photo Cache",
            home + "/Downloads",
        ]
    }

    private static func sensitive(_ path: String) -> Bool {
        let lower = path.lowercased()
        let banned = [
            "keychain", "password", "passwd", "credential", "logins.json", "key4.db",
            "login data", "qingling",
        ]
        return banned.contains { lower.contains($0) }
    }

    private static func language(_ path: String) -> Bool {
        let lower = path.lowercased()
        guard lower.hasSuffix(".lproj") else { return false }
        guard lower.contains(".app/contents/") else { return false }
        let apps = ["/Applications/", home + "/Applications/"]
        guard apps.contains(where: { path.hasPrefix($0) }) else { return false }
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent.lowercased()
        let keep: Set<String> = ["en", "english", "base", "zh", "zh-hans", "zh_cn", "zh-cn", "zh-hant", "zh_tw", "zh-hk"]
        if keep.contains(name) { return false }
        if lower.contains("1password") || lower.contains("iina") { return false }
        return true
    }

    private static func bundle(_ path: String) -> Bool {
        guard path.lowercased().hasSuffix(".app") else { return false }
        if path.hasPrefix("/System") || path.hasPrefix("/Library") { return false }
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
        if parent == "/Applications" || parent == home + "/Applications" { return true }
        if parent.hasPrefix("/Applications/") || parent.hasPrefix(home + "/Applications/") { return true }
        return false
    }

    private static func leftover(_ path: String) -> Bool {
        let library = home + "/Library/"
        guard path.hasPrefix(library) else { return false }
        let denied = ["/Library/Keychains", "/Library/Mail", "/Library/Safari", "/Library/Cookies"]
        if denied.contains(where: { path.contains($0) }) { return false }
        return true
    }

    private static func backupFolder(_ path: String) -> Bool {
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard name.hasPrefix("青零隐私备份") else { return false }
        let temp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        return parent == temp
    }

    private static func privacy(_ path: String) -> Bool {
        let markers = [
            "/Library/Safari/LocalStorage",
            "/Library/Safari/Form Values",
            "/Library/Cookies/Cookies.binarycookies",
            "Cookies.binarycookies",
            "/Local Storage",
            "/storage/default",
        ]
        return markers.contains { path.contains($0) }
    }
}

enum Trasher {
    struct Outcome: Sendable {
        var moved: Bool
        var message: String
    }

    static func moveToTrash(_ path: String, purpose: TrashPurpose) -> Outcome {
        guard PathGuard.allows(path, purpose: purpose) else {
            return Outcome(moved: false, message: "路径不在允许范围内，已跳过")
        }
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            Diagnostics.log("移入废纸篓 \(path)")
            return Outcome(moved: true, message: "")
        } catch {
            let ns = error as NSError
            let message: String
            if ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteNoPermissionError {
                message = "没有写入权限"
            } else if ns.domain == NSCocoaErrorDomain && ns.code == NSFileNoSuchFileError {
                message = "文件已经不在了"
            } else {
                message = "正在使用或无法移入废纸篓"
            }
            Diagnostics.log("跳过 \(path)：\(message)")
            return Outcome(moved: false, message: message)
        }
    }
}
