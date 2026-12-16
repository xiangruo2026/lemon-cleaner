import Foundation

enum FileMeasure {
    static func byteSize(of url: URL, counter: ScanCounter?, stopped: () -> Bool) -> UInt64 {
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey, .isDirectoryKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        if values.isRegularFile == true {
            counter?.add(1)
            return UInt64(max(0, values.fileSize ?? 0))
        }
        guard values.isDirectory == true || directoryExists(url) else { return 0 }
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
            if seen % 64 == 0, stopped() { return total }
            guard let info = try? item.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]) else {
                continue
            }
            if info.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if info.isRegularFile == true {
                counter?.add(1)
                total += UInt64(max(0, info.fileSize ?? 0))
            }
        }
        return total
    }

    static func isSymlink(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
        return values?.isSymbolicLink == true
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue && !isSymlink(url)
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    static func standardized(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func directoryExists(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }
}
