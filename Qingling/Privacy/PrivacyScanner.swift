import Foundation
import SQLite3

enum PrivacyScanner {
    private static let allowedSQL: Set<String> = [
        "DELETE FROM urls",
        "DELETE FROM visits",
        "DELETE FROM visit_source",
        "DELETE FROM downloads",
        "DELETE FROM downloads_url_chains",
        "DELETE FROM keyword_search_terms",
        "DELETE FROM cookies",
        "DELETE FROM autofill",
        "DELETE FROM history_items",
        "DELETE FROM history_visits",
        "DELETE FROM history_tombstones",
        "DELETE FROM moz_historyvisits",
        "DELETE FROM moz_inputhistory",
        "DELETE FROM moz_cookies",
        "DELETE FROM moz_formhistory",
        "UPDATE moz_places SET visit_count = 0, last_visit_date = NULL WHERE id NOT IN (SELECT fk FROM moz_bookmarks WHERE fk IS NOT NULL)",
    ]

    static func scan(stopped: () -> Bool) -> PrivacyReport {
        let home = NSHomeDirectory()
        let browsers = [
            safari(home: home, stopped: stopped),
            chrome(home: home, stopped: stopped),
            edge(home: home, stopped: stopped),
            firefox(home: home, stopped: stopped),
        ]
        return PrivacyReport(browsers: browsers)
    }

    static func clean(_ browsers: [PrivacyBrowser]) -> PrivacyOutcome {
        let selected = browsers.flatMap(\.categories).filter { $0.selected && $0.count > 0 }
        var files: [String] = []
        var databases: [PrivacyDatabase] = []
        var plists: [String] = []
        for category in selected {
            files.append(contentsOf: category.files)
            databases.append(contentsOf: category.databases)
            plists.append(contentsOf: category.plistResets)
        }
        var backupPaths = files + plists + databases.map(\.path)
        backupPaths.append(contentsOf: databases.flatMap { sideFiles($0.path) })
        let unique = Array(Set(backupPaths)).filter { FileManager.default.fileExists(atPath: $0) }
        guard !unique.isEmpty else {
            return PrivacyOutcome(removed: 0, skipped: ["没有可清理的记录"], backupFailed: false)
        }
        guard let backup = makeBackup(unique) else {
            return PrivacyOutcome(removed: 0, skipped: ["备份没有移入废纸篓，已停止清理"], backupFailed: true)
        }
        _ = backup
        var removed = 0
        var skipped: [String] = []
        for database in databases {
            if runSQL(database) {
                removed += 1
            } else {
                skipped.append(database.path + " 正在使用或无法写入")
            }
        }
        for path in plists {
            if clearDownloads(path) {
                removed += 1
            } else {
                skipped.append(path + " 无法改写")
            }
        }
        for path in files {
            let outcome = Trasher.moveToTrash(path, purpose: .privacyArtifact)
            if outcome.moved {
                removed += 1
            } else {
                skipped.append(Format.tilde(path) + " " + outcome.message)
            }
        }
        return PrivacyOutcome(removed: removed, skipped: skipped, backupFailed: false)
    }

    private static func makeBackup(_ paths: [String]) -> Bool {
        let stamp = Int(Date().timeIntervalSince1970)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("青零隐私备份-\(stamp)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var lines = ["青零隐私备份", "这些是清理前的副本。从废纸篓放回原处即可恢复。", "不包含已保存的密码。", ""]
            for path in paths {
                let source = URL(fileURLWithPath: path)
                let dest = folder.appendingPathComponent(UUID().uuidString + "-" + source.lastPathComponent)
                try FileManager.default.copyItem(at: source, to: dest)
                lines.append(path)
            }
            let manifest = lines.joined(separator: "\n").data(using: .utf8) ?? Data()
            try manifest.write(to: folder.appendingPathComponent("说明.txt"))
        } catch {
            Diagnostics.log("隐私备份复制失败 \(error.localizedDescription)")
            return false
        }
        let outcome = Trasher.moveToTrash(folder.path, purpose: .privacyBackup)
        if !outcome.moved {
            Diagnostics.log("隐私备份未能移入废纸篓")
            return false
        }
        return true
    }

    private static func sideFiles(_ path: String) -> [String] {
        [path + "-wal", path + "-shm"].filter { FileManager.default.fileExists(atPath: $0) }
    }

    private static func runSQL(_ database: PrivacyDatabase) -> Bool {
        for statement in database.statements where !allowedSQL.contains(statement) {
            return false
        }
        var db: OpaquePointer?
        guard sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return false
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 1200)
        var applied = false
        for statement in database.statements where allowedSQL.contains(statement) {
            if sqlite3_exec(db, statement, nil, nil, nil) == SQLITE_OK {
                applied = true
            }
        }
        return applied
    }

    private static func clearDownloads(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url),
              var plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return false }
        plist["DownloadHistory"] = [Any]()
        guard let out = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0) else {
            return false
        }
        return (try? out.write(to: url, options: .atomic)) != nil
    }

    private static func safari(home: String, stopped: () -> Bool) -> PrivacyBrowser {
        let bases = [
            home + "/Library/Safari",
            home + "/Library/Containers/com.apple.Safari/Data/Library/Safari",
        ]
        let history = bases.map { $0 + "/History.db" }.filter(exists)
        let downloads = bases.map { $0 + "/Downloads.plist" }.filter(exists)
        let forms = bases.map { $0 + "/Form Values" }.filter(exists)
        let storage = bases.map { $0 + "/LocalStorage" }.filter(exists)
        let cookies = [
            home + "/Library/Cookies/Cookies.binarycookies",
            home + "/Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies",
        ].filter(exists)
        var categories: [PrivacyCategory] = []
        categories.append(category(
            id: "safari-history",
            title: "浏览历史",
            detail: "访问过的网页记录",
            count: history.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM history_visits") },
            selectedDefault: true,
            databases: history.map { PrivacyDatabase(path: $0, statements: [
                "DELETE FROM history_visits",
                "DELETE FROM history_items",
                "DELETE FROM history_tombstones",
            ]) }
        ))
        let downloadCount = downloads.reduce(0) { $0 + downloadPlistCount($1) }
        categories.append(category(
            id: "safari-downloads",
            title: "下载历史",
            detail: "只删除记录，不删除下载的文件",
            count: downloadCount,
            selectedDefault: true,
            plists: downloads
        ))
        categories.append(category(
            id: "safari-cookies",
            title: "Cookie",
            detail: "清理后网站需要重新登录",
            count: cookies.reduce(0) { $0 + cookieCount($1) },
            selectedDefault: true,
            files: cookies
        ))
        categories.append(category(
            id: "safari-autofill",
            title: "自动填充",
            detail: "输入时的自动填充记录",
            count: forms.reduce(0) { $0 + fileCount($1, stopped: stopped) },
            selectedDefault: false,
            files: forms
        ))
        categories.append(category(
            id: "safari-storage",
            title: "本地存储",
            detail: "网页存在本机的数据",
            count: storage.reduce(0) { $0 + fileCount($1, stopped: stopped) },
            selectedDefault: true,
            files: storage
        ))
        return PrivacyBrowser(
            id: "safari",
            title: "Safari",
            bundleID: "com.apple.Safari",
            expanded: true,
            note: "",
            categories: categories
        )
    }

    private static func chrome(home: String, stopped: () -> Bool) -> PrivacyBrowser {
        chromium(
            id: "chrome",
            title: "Chrome",
            bundleID: "com.google.Chrome",
            root: home + "/Library/Application Support/Google/Chrome",
            stopped: stopped
        )
    }

    private static func edge(home: String, stopped: () -> Bool) -> PrivacyBrowser {
        chromium(
            id: "edge",
            title: "Microsoft Edge",
            bundleID: "com.microsoft.edgemac",
            root: home + "/Library/Application Support/Microsoft Edge",
            stopped: stopped
        )
    }

    private static func chromium(id: String, title: String, bundleID: String, root: String, stopped: () -> Bool) -> PrivacyBrowser {
        let profiles = chromiumProfiles(root)
        func paths(_ name: String) -> [String] { profiles.map { $0 + "/" + name }.filter(exists) }
        let history = paths("History")
        let cookies = paths("Cookies") + paths("Network/Cookies")
        let webData = paths("Web Data")
        let storage = paths("Local Storage")
        var categories: [PrivacyCategory] = []
        categories.append(category(
            id: id + "-history",
            title: "浏览历史",
            detail: "访问过的网页记录",
            count: history.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM urls") },
            selectedDefault: true,
            databases: history.map { PrivacyDatabase(path: $0, statements: [
                "DELETE FROM visits",
                "DELETE FROM urls",
                "DELETE FROM visit_source",
                "DELETE FROM keyword_search_terms",
            ]) }
        ))
        categories.append(category(
            id: id + "-downloads",
            title: "下载历史",
            detail: "只删除记录，不删除下载的文件",
            count: history.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM downloads") },
            selectedDefault: true,
            databases: history.map { PrivacyDatabase(path: $0, statements: [
                "DELETE FROM downloads_url_chains",
                "DELETE FROM downloads",
            ]) }
        ))
        categories.append(category(
            id: id + "-cookies",
            title: "Cookie",
            detail: "清理后网站需要重新登录",
            count: cookies.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM cookies") },
            selectedDefault: true,
            databases: cookies.map { PrivacyDatabase(path: $0, statements: ["DELETE FROM cookies"]) }
        ))
        categories.append(category(
            id: id + "-autofill",
            title: "自动填充",
            detail: "输入时的自动填充记录",
            count: webData.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM autofill") },
            selectedDefault: false,
            databases: webData.map { PrivacyDatabase(path: $0, statements: ["DELETE FROM autofill"]) }
        ))
        categories.append(category(
            id: id + "-storage",
            title: "本地存储",
            detail: "网页存在本机的数据",
            count: storage.reduce(0) { $0 + fileCount($1, stopped: stopped) },
            selectedDefault: true,
            files: storage
        ))
        return PrivacyBrowser(id: id, title: title, bundleID: bundleID, expanded: false, note: "", categories: categories)
    }

    private static func firefox(home: String, stopped: () -> Bool) -> PrivacyBrowser {
        let profiles = firefoxProfiles(home)
        func paths(_ name: String) -> [String] { profiles.map { $0 + "/" + name }.filter(exists) }
        let places = paths("places.sqlite")
        let cookies = paths("cookies.sqlite")
        let forms = paths("formhistory.sqlite")
        let storage = paths("storage/default")
        var categories: [PrivacyCategory] = []
        categories.append(category(
            id: "firefox-history",
            title: "浏览历史",
            detail: "访问过的网页记录",
            count: places.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM moz_historyvisits") },
            selectedDefault: true,
            databases: places.map { PrivacyDatabase(path: $0, statements: [
                "DELETE FROM moz_historyvisits",
                "UPDATE moz_places SET visit_count = 0, last_visit_date = NULL WHERE id NOT IN (SELECT fk FROM moz_bookmarks WHERE fk IS NOT NULL)",
            ]) }
        ))
        categories.append(category(
            id: "firefox-downloads",
            title: "下载历史",
            detail: "和浏览历史存在同一个数据库，清理浏览历史时一并去掉",
            count: 0,
            selectedDefault: false
        ))
        categories.append(category(
            id: "firefox-cookies",
            title: "Cookie",
            detail: "清理后网站需要重新登录",
            count: cookies.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM moz_cookies") },
            selectedDefault: true,
            databases: cookies.map { PrivacyDatabase(path: $0, statements: ["DELETE FROM moz_cookies"]) }
        ))
        categories.append(category(
            id: "firefox-autofill",
            title: "自动填充",
            detail: "输入时的自动填充记录",
            count: forms.reduce(0) { $0 + countSQL($1, "SELECT COUNT(*) FROM moz_formhistory") },
            selectedDefault: false,
            databases: forms.map { PrivacyDatabase(path: $0, statements: ["DELETE FROM moz_formhistory"]) }
        ))
        categories.append(category(
            id: "firefox-storage",
            title: "本地存储",
            detail: "网页存在本机的数据",
            count: storage.reduce(0) { $0 + fileCount($1, stopped: stopped) },
            selectedDefault: true,
            files: storage
        ))
        return PrivacyBrowser(id: "firefox", title: "Firefox", bundleID: "org.mozilla.firefox", expanded: false, note: "", categories: categories)
    }

    private static func category(
        id: String,
        title: String,
        detail: String,
        count: Int,
        selectedDefault: Bool,
        databases: [PrivacyDatabase] = [],
        files: [String] = [],
        plists: [String] = []
    ) -> PrivacyCategory {
        PrivacyCategory(
            id: id,
            title: title,
            detail: detail,
            count: count,
            selected: selectedDefault && count > 0,
            databases: databases,
            files: files,
            plistResets: plists
        )
    }

    private static func chromiumProfiles(_ root: String) -> [String] {
        let url = URL(fileURLWithPath: root)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return children.compactMap { child in
            let name = child.lastPathComponent
            guard name == "Default" || name == "System Profile" || name.hasPrefix("Profile ") else { return nil }
            let history = child.appendingPathComponent("History")
            return FileManager.default.fileExists(atPath: history.path) ? child.path : nil
        }
    }

    private static func firefoxProfiles(_ home: String) -> [String] {
        let root = home + "/Library/Application Support/Firefox"
        let ini = root + "/profiles.ini"
        guard let text = try? String(contentsOfFile: ini, encoding: .utf8) else { return [] }
        var profiles: [String] = []
        var path = ""
        var relative = true
        func flush() {
            guard !path.isEmpty else { return }
            let full = relative ? root + "/" + path : path
            profiles.append(full)
            path = ""
            relative = true
        }
        for line in text.split(separator: "\n") {
            let raw = String(line).trimmingCharacters(in: .whitespaces)
            if raw.hasPrefix("[") { flush(); continue }
            if raw.hasPrefix("Path=") { path = String(raw.dropFirst(5)) }
            if raw.hasPrefix("IsRelative=") { relative = raw != "IsRelative=0" }
        }
        flush()
        return profiles
    }

    private static func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    private static func countSQL(_ path: String, _ sql: String) -> Int {
        guard sql.hasPrefix("SELECT COUNT(*)") else { return 0 }
        var db: OpaquePointer?
        let encoded = path.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed) ?? path
        let uri = "file:" + encoded + "?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return 0
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return max(0, Int(sqlite3_column_int(statement, 0)))
    }

    private static func downloadPlistCount(_ path: String) -> Int {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let items = plist["DownloadHistory"] as? [Any]
        else { return 0 }
        return items.count
    }

    private static func cookieCount(_ path: String) -> Int {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return 0 }
        guard data.count >= 8, data.prefix(4) == Data("cook".utf8) else { return exists(path) ? 1 : 0 }
        let pages = Int(be(data, 4))
        guard pages > 0, pages < 10_000 else { return 0 }
        var offset = 8
        var sizes: [Int] = []
        for _ in 0..<pages {
            guard offset + 4 <= data.count else { return 0 }
            sizes.append(Int(be(data, offset)))
            offset += 4
        }
        var total = 0
        for size in sizes {
            guard size >= 8, offset + 4 < data.count else { break }
            let count = Int(le(data, offset + 4))
            if count > 0 && count < 1_000_000 { total += count }
            offset += size
        }
        return total
    }

    private static func fileCount(_ path: String, stopped: () -> Bool) -> Int {
        let url = URL(fileURLWithPath: path)
        if !FileMeasure.isDirectory(url) { return exists(path) ? 1 : 0 }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else { return 0 }
        var count = 0
        for case let item as URL in enumerator {
            if count % 80 == 0, stopped() { break }
            if FileMeasure.isSymlink(item) {
                enumerator.skipDescendants()
                continue
            }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: item.path, isDirectory: &isDir), !isDir.boolValue {
                count += 1
            }
        }
        return count
    }

    private static func be(_ data: Data, _ offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1])
        let b2 = UInt32(data[offset + 2])
        let b3 = UInt32(data[offset + 3])
        return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }

    private static func le(_ data: Data, _ offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1])
        let b2 = UInt32(data[offset + 2])
        let b3 = UInt32(data[offset + 3])
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
}
