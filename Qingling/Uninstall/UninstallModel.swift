import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class UninstallModel {
    var apps: [InstalledApp] = []
    var selectedID: String?
    var query = ""
    var scanning = false
    var working = false
    var loaded = false
    var message = ""
    var showQuitAlert = false
    private var gate: ScanGate?

    var filtered: [InstalledApp] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return apps }
        return apps.filter {
            $0.name.lowercased().contains(text) || $0.bundleID.lowercased().contains(text)
        }
    }

    var selected: InstalledApp? {
        if let selectedID, let app = apps.first(where: { $0.id == selectedID }) { return app }
        return filtered.first
    }

    func scanIfNeeded() {
        guard !loaded else { return }
        scan()
    }

    func scan() {
        gate?.cancel()
        let gate = ScanGate()
        self.gate = gate
        let counter = ScanCounter()
        scanning = true
        message = ""
        Task {
            let found = await Task.detached(priority: .utility) {
                UninstallScanner.scan(stopped: { gate.isCancelled }, counter: counter)
            }.value
            guard !gate.isCancelled else { return }
            apps = found
            if selectedID == nil { selectedID = found.first?.id }
            scanning = false
            loaded = true
        }
    }

    func select(_ id: String) {
        selectedID = id
        message = ""
    }

    func toggle(_ path: String) {
        guard let appIndex = apps.firstIndex(where: { $0.id == selected?.id }) else { return }
        guard let itemIndex = apps[appIndex].leftovers.firstIndex(where: { $0.path == path }) else { return }
        guard apps[appIndex].leftovers[itemIndex].enabled else { return }
        apps[appIndex].leftovers[itemIndex].selected.toggle()
    }

    func requestUninstall() {
        guard let app = selected else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        if running.isEmpty {
            perform()
        } else {
            showQuitAlert = true
        }
    }

    func quitAndUninstall() {
        guard let app = selected else { return }
        for item in NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID) {
            item.terminate()
        }
        Task {
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(200))
                if NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty { break }
            }
            if !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty {
                message = "应用仍在运行，没有卸载"
                return
            }
            perform()
        }
    }

    private func perform() {
        guard let app = selected else { return }
        let jobs = app.leftovers.filter { $0.enabled && $0.selected && $0.kind != .daemon }
        let appID = app.id
        working = true
        Task {
            let summary = await Task.detached(priority: .utility) { () -> (Int, UInt64, [String]) in
                var moved = 0
                var bytes: UInt64 = 0
                var skipped: [String] = []
                let ordered = jobs.sorted { ($0.kind == .app ? 1 : 0) < ($1.kind == .app ? 1 : 0) }
                for job in ordered {
                    let purpose: TrashPurpose = job.kind == .app ? .uninstallBundle : .uninstallLeftover
                    let outcome = Trasher.moveToTrash(job.path, purpose: purpose)
                    if outcome.moved {
                        moved += 1
                        bytes += job.bytes
                    } else {
                        skipped.append(Format.tilde(job.path) + " " + outcome.message)
                    }
                }
                return (moved, bytes, skipped)
            }.value
            working = false
            if summary.2.isEmpty {
                message = "已移入废纸篓 \(Format.bytes(summary.1))"
            } else {
                message = "移入废纸篓 \(summary.0) 项，跳过 \(summary.2.count) 项"
            }
            apps.removeAll { $0.id == appID }
            selectedID = apps.first?.id
        }
    }
}
