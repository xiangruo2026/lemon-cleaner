import Foundation
import Observation

@MainActor
@Observable
final class CleanModel {
    var phase: Phase = .home
    var groups: [CleanGroup] = []
    var scanLabel = "准备扫描"
    var fileCount = 0
    var elapsed = 0
    var outcome = CleanOutcome(movedBytes: 0, movedCount: 0, skipped: [])
    var error = ""
    private var gate: ScanGate?
    private var started = Date()

    enum Phase: Equatable {
        case home
        case scanning
        case results
        case cleaning
        case done
    }

    var totalBytes: UInt64 {
        groups.reduce(0) { $0 + $1.bytes }
    }

    var selectedBytes: UInt64 {
        groups.flatMap(\.items).filter { $0.enabled && $0.selected }.reduce(0) { $0 + $1.bytes }
    }

    var selectedCount: Int {
        groups.flatMap(\.items).filter { $0.enabled && $0.selected }.count
    }

    func scan() {
        gate?.cancel()
        let gate = ScanGate()
        self.gate = gate
        let counter = ScanCounter()
        phase = .scanning
        error = ""
        scanLabel = "正在扫描"
        fileCount = 0
        started = Date()
        Task {
            let ticker = Task { @MainActor in
                while !Task.isCancelled {
                    let snap = counter.snapshot()
                    if !snap.0.isEmpty { self.scanLabel = snap.0 }
                    self.fileCount = snap.1
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
            let report = await Task.detached(priority: .utility) {
                CleanScanner.scan(stopped: { gate.isCancelled }, counter: counter)
            }.value
            ticker.cancel()
            guard !gate.isCancelled else { return }
            groups = report.groups
            fileCount = report.files
            elapsed = max(1, Int(Date().timeIntervalSince(started)))
            error = report.error ?? ""
            phase = report.error == nil ? .results : .home
            Diagnostics.log("扫描结束，\(report.files) 个文件，\(groups.count) 组")
        }
    }

    func cancelScan() {
        gate?.cancel()
        phase = .home
    }

    func toggleGroup(_ id: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        let mark = groupMark(groups[index])
        let turnOn = mark != .on
        var group = groups[index]
        for itemIndex in group.items.indices where group.items[itemIndex].enabled {
            group.items[itemIndex].selected = turnOn
        }
        groups[index] = group
    }

    func toggleExpandedGroup(_ id: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].expanded.toggle()
    }

    func toggleItem(_ id: String) {
        mutate(id) { item in
            guard item.enabled else { return }
            item.selected.toggle()
        }
    }

    func toggleExpandedItem(_ id: String) {
        mutate(id) { $0.expanded.toggle() }
    }

    func clearSelection() {
        for groupIndex in groups.indices {
            for itemIndex in groups[groupIndex].items.indices where groups[groupIndex].items[itemIndex].enabled {
                groups[groupIndex].items[itemIndex].selected = false
            }
        }
    }

    func groupMark(_ group: CleanGroup) -> SelectionMark {
        let enabled = group.items.filter(\.enabled)
        if enabled.isEmpty { return .none }
        let selected = enabled.filter(\.selected).count
        if selected == 0 { return .off }
        if selected == enabled.count { return .on }
        return .mixed
    }

    func clean() {
        let jobs: [(String, UInt64, TrashPurpose)] = groups.flatMap(\.items).flatMap { item in
            guard item.enabled, item.selected else { return [(String, UInt64, TrashPurpose)]() }
            let purpose = item.purpose
            return item.targets.map { path in
                let bytes = item.details.first { $0.path == path }?.bytes ?? (item.targets.count == 1 ? item.bytes : 0)
                return (path, bytes, purpose)
            }
        }
        phase = .cleaning
        Task {
            let result = await Task.detached(priority: .utility) { () -> CleanOutcome in
                var seen = Set<String>()
                var movedBytes: UInt64 = 0
                var movedCount = 0
                var skipped: [CleanSkip] = []
                for job in jobs {
                    let key = URL(fileURLWithPath: job.0).standardizedFileURL.path
                    if !seen.insert(key).inserted { continue }
                    let outcome = Trasher.moveToTrash(job.0, purpose: job.2)
                    if outcome.moved {
                        movedBytes += job.1
                        movedCount += 1
                    } else {
                        skipped.append(CleanSkip(path: job.0, message: outcome.message))
                    }
                }
                return CleanOutcome(movedBytes: movedBytes, movedCount: movedCount, skipped: skipped)
            }.value
            outcome = result
            phase = .done
            let defaults = UserDefaults.standard
            defaults.set(Date(), forKey: PrefKey.lastCleanDate)
            defaults.set(String(result.movedBytes), forKey: PrefKey.lastCleanBytes)
            Diagnostics.log("清理完成，移入废纸篓 \(result.movedCount) 项")
        }
    }

    func backHome() {
        phase = .home
        groups = []
    }

    private func mutate(_ id: String, _ body: (inout CleanItem) -> Void) {
        for groupIndex in groups.indices {
            guard let itemIndex = groups[groupIndex].items.firstIndex(where: { $0.id == id }) else { continue }
            var item = groups[groupIndex].items[itemIndex]
            body(&item)
            groups[groupIndex].items[itemIndex] = item
            return
        }
    }
}
