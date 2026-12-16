import CoreGraphics
import Foundation

enum SpaceScanner {
    static func volumes() -> [VolumeInfo] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeTotalCapacityKey,
            .volumeIsLocalKey,
        ]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
        var result: [VolumeInfo] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: keys)
            if values?.volumeIsLocal == false { continue }
            let name = values?.volumeName ?? url.lastPathComponent
            let available = Format.capacity(
                important: values?.volumeAvailableCapacityForImportantUsage,
                fallback: values?.volumeAvailableCapacity
            )
            let total = UInt64(max(0, values?.volumeTotalCapacity ?? 0))
            result.append(VolumeInfo(name: name, root: url, available: available, total: total))
        }
        return result
    }

    static func children(of url: URL, counter: ScanCounter, stopped: () -> Bool) -> [SpaceNode] {
        counter.setLabel(url.lastPathComponent)
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey, .isVolumeKey, .fileSizeKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey],
            options: []
        ) else { return [] }
        var nodes: [SpaceNode] = []
        for item in items {
            if stopped() { break }
            if FileMeasure.isSymlink(item) { continue }
            let name = item.lastPathComponent
            if name == ".DS_Store" { continue }
            let values = try? item.resourceValues(forKeys: [.isVolumeKey, .isPackageKey, .isDirectoryKey, .fileSizeKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            let isPackage = values?.isPackage == true
            let isDirectory = (values?.isDirectory == true) || isPackage
            let bytes: UInt64
            if values?.isVolume == true {
                let total = values?.volumeTotalCapacity ?? 0
                let avail = values?.volumeAvailableCapacity ?? 0
                bytes = UInt64(max(0, total - avail))
            } else if values?.isDirectory == true || isPackage {
                bytes = FileMeasure.byteSize(of: item, counter: counter, stopped: stopped)
            } else {
                counter.add(1)
                bytes = UInt64(max(0, values?.fileSize ?? 0))
            }
            if bytes == 0, name.hasPrefix(".") { continue }
            let naming = label(name)
            nodes.append(SpaceNode(
                id: item.path,
                title: naming.0,
                subtitle: naming.1,
                url: item,
                bytes: bytes,
                isDirectory: isDirectory && !isPackage,
                isPackage: isPackage
            ))
        }
        return nodes.sorted { $0.bytes > $1.bytes }
    }

    static func crumbs(url: URL, volume: VolumeInfo) -> [SpaceCrumb] {
        var items = [SpaceCrumb(title: volume.name, url: volume.root)]
        let root = volume.root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        if path == root || path == "/" && root == "/" { return items }
        let prefix = root == "/" ? "" : root
        let rest = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
        var built = prefix
        for part in rest.split(separator: "/").map(String.init) where !part.isEmpty {
            built += "/" + part
            if built.isEmpty { built = "/" }
            let title = part == "Users" ? "用户" : label(part).0
            let crumbURL = URL(fileURLWithPath: built.isEmpty ? "/" : built)
            items.append(SpaceCrumb(title: title, url: crumbURL))
        }
        return items
    }

    static func label(_ name: String) -> (String, String) {
        let map = [
            "Library": "资源库",
            "Developer": "开发",
            "Downloads": "下载",
            "Documents": "文稿",
            "Movies": "影片",
            "Desktop": "桌面",
            "Music": "音乐",
            "Pictures": "图片",
            "Public": "公共",
            "Applications": "应用程序",
            "System": "系统",
            "Users": "用户",
            "Volumes": "宗卷",
            "private": "私有",
            "usr": "用户程序",
            "opt": "可选",
            "tmp": "临时",
            "var": "变量",
        ]
        if let title = map[name] { return (title, name) }
        return (name, "")
    }
}

enum Treemap {
    struct Input {
        var id: String
        var value: Double
    }

    static func frames(_ items: [Input], in rect: CGRect) -> [String: CGRect] {
        let cleaned = items.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        guard !cleaned.isEmpty, rect.width > 8, rect.height > 8 else { return [:] }
        var output: [String: CGRect] = [:]
        var remaining = cleaned
        var free = rect
        while !remaining.isEmpty, free.width > 1, free.height > 1 {
            let horizontal = free.width >= free.height
            let side = Double(horizontal ? free.height : free.width)
            var row: [Input] = []
            var sum = 0.0
            var best = Double.greatestFiniteMagnitude
            for item in remaining {
                let trial = row + [item]
                let trialSum = sum + item.value
                let score = worst(trial, sum: trialSum, side: side)
                if row.isEmpty || score <= best {
                    row = trial
                    sum = trialSum
                    best = score
                } else {
                    break
                }
            }
            let total = remaining.reduce(0.0) { $0 + $1.value }
            let fraction = total > 0 ? sum / total : 1
            let rowRect: CGRect
            if horizontal {
                let width = max(1, free.width * fraction)
                rowRect = CGRect(x: free.minX, y: free.minY, width: width, height: free.height)
                free = CGRect(x: free.minX + width, y: free.minY, width: max(0, free.width - width), height: free.height)
            } else {
                let height = max(1, free.height * fraction)
                rowRect = CGRect(x: free.minX, y: free.minY, width: free.width, height: height)
                free = CGRect(x: free.minX, y: free.minY + height, width: free.width, height: max(0, free.height - height))
            }
            place(row, sum: sum, in: rowRect, alongWidth: !horizontal, into: &output)
            remaining.removeFirst(row.count)
        }
        return output
    }

    private static func place(_ row: [Input], sum: Double, in rect: CGRect, alongWidth: Bool, into output: inout [String: CGRect]) {
        var cursor: CGFloat = 0
        let span = alongWidth ? rect.width : rect.height
        for item in row {
            let fraction = sum > 0 ? item.value / sum : 0
            let length = span * CGFloat(fraction)
            let frame: CGRect
            if alongWidth {
                frame = CGRect(x: rect.minX + cursor, y: rect.minY, width: length, height: rect.height)
            } else {
                frame = CGRect(x: rect.minX, y: rect.minY + cursor, width: rect.width, height: length)
            }
            let dx = min(3, max(0, frame.width / 5))
            let dy = min(3, max(0, frame.height / 5))
            let padded = frame.insetBy(dx: dx, dy: dy)
            if padded.width > 1, padded.height > 1 {
                output[item.id] = padded
            }
            cursor += length
        }
    }

    private static func worst(_ row: [Input], sum: Double, side: Double) -> Double {
        guard sum > 0, side > 0 else { return .greatestFiniteMagnitude }
        var score = 0.0
        for item in row where item.value > 0 {
            let left = (side * side * item.value) / (sum * sum)
            let right = (sum * sum) / (side * side * item.value)
            score = max(score, left, right)
        }
        return score
    }
}
