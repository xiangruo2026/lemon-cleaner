import Foundation

enum Diagnostics {
    private static let lock = NSLock()

    static func log(_ message: String) {
        lock.lock()
        defer { lock.unlock() }
        let line = stamp() + " " + message + "\n"
        guard let data = line.data(using: .utf8) else { return }
        let url = logURL()
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                return
            }
        }
        try? data.write(to: url, options: .atomic)
    }

    static func exportText() -> String {
        lock.lock()
        defer { lock.unlock() }
        let header = """
        青零诊断日志
        版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0")
        标识 io.github.xiangruo2026.qingling
        系统 \(ProcessInfo.processInfo.operatingSystemVersionString)
        完全磁盘访问 \(DiskAccess.isGranted() ? "已授权" : "未授权")
        这份文件只保存在本机，不会上传。

        """
        let body = (try? String(contentsOf: logURL(), encoding: .utf8)) ?? "（还没有运行记录）\n"
        return header + body
    }

    static func logURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Qingling/qingling.log", isDirectory: false)
    }

    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date())
    }
}
