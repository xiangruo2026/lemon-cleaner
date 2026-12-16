import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class PrivacyModel {
    var browsers: [PrivacyBrowser] = []
    var scanning = false
    var cleaning = false
    var loaded = false
    var message = ""
    var showQuitAlert = false
    var runningNames: [String] = []
    private var gate: ScanGate?

    var selectedCount: Int {
        browsers.flatMap(\.categories).filter(\.selected).reduce(0) { $0 + $1.count }
    }

    func scanIfNeeded() {
        guard !loaded, !scanning else { return }
        scan()
    }

    func scan() {
        gate?.cancel()
        let gate = ScanGate()
        self.gate = gate
        scanning = true
        message = ""
        Task {
            let report = await Task.detached(priority: .utility) {
                PrivacyScanner.scan(stopped: { gate.isCancelled })
            }.value
            guard !gate.isCancelled else { return }
            browsers = report.browsers
            scanning = false
            loaded = true
        }
    }

    func toggleBrowser(_ id: String) {
        guard let index = browsers.firstIndex(where: { $0.id == id }) else { return }
        let selectable = browsers[index].categories.filter { $0.count > 0 }
        let turnOn = !selectable.allSatisfy(\.selected)
        for categoryIndex in browsers[index].categories.indices where browsers[index].categories[categoryIndex].count > 0 {
            browsers[index].categories[categoryIndex].selected = turnOn
        }
    }

    func toggleExpanded(_ id: String) {
        guard let index = browsers.firstIndex(where: { $0.id == id }) else { return }
        browsers[index].expanded.toggle()
    }

    func toggleCategory(_ id: String) {
        for browserIndex in browsers.indices {
            guard let categoryIndex = browsers[browserIndex].categories.firstIndex(where: { $0.id == id }) else { continue }
            guard browsers[browserIndex].categories[categoryIndex].count > 0 else { return }
            browsers[browserIndex].categories[categoryIndex].selected.toggle()
            return
        }
    }

    func browserMark(_ browser: PrivacyBrowser) -> SelectionMark {
        let selectable = browser.categories.filter { $0.count > 0 }
        if selectable.isEmpty { return .none }
        let selected = selectable.filter(\.selected).count
        if selected == 0 { return .off }
        if selected == selectable.count { return .on }
        return .mixed
    }

    func requestClean() {
        runningNames = runningBrowsers()
        if runningNames.isEmpty {
            perform()
        } else {
            showQuitAlert = true
        }
    }

    func quitAndClean() {
        for browser in browsers where browser.categories.contains(where: { $0.selected && $0.count > 0 }) {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleID) {
                app.terminate()
            }
        }
        Task {
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(200))
                if runningBrowsers().isEmpty { break }
            }
            perform()
        }
    }

    private func perform() {
        let snapshot = browsers
        let chosen = selectedCount
        cleaning = true
        message = ""
        Task {
            let outcome = await Task.detached(priority: .utility) {
                PrivacyScanner.clean(snapshot)
            }.value
            cleaning = false
            if outcome.backupFailed {
                message = outcome.skipped.first ?? "备份失败，没有清理"
            } else if outcome.skipped.isEmpty {
                message = "已清理 \(Format.count(chosen)) 项，备份在废纸篓的「青零隐私备份」里"
            } else {
                message = "已处理一部分。跳过 \(outcome.skipped.count) 处：\(outcome.skipped.prefix(3).joined(separator: "；"))"
            }
            scan()
        }
    }

    private func runningBrowsers() -> [String] {
        let selectedIDs = Set(browsers.filter { $0.categories.contains { $0.selected && $0.count > 0 } }.map(\.bundleID))
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard let id = app.bundleIdentifier, selectedIDs.contains(id) else { return nil }
            return app.localizedName ?? id
        }
    }
}
