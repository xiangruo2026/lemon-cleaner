import AppKit
import SwiftUI
import Darwin
import Foundation
import Observation
import ServiceManagement
import WidgetKit

enum JunkState: Equatable {
    case idle
    case scanning
    case ready(UInt64)
    case cleaning
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var snapshot = MetricsSnapshot.empty
    private(set) var topApps: [MemoryApp] = []
    private(set) var junkState: JunkState = .idle
    private(set) var panelOpen = false
    var updateMessage = "尚未检查"
    var updateURL: URL?
    var checkingUpdate = false
    var launchNote = ""

    var style: MonitorStyle = .preferred {
        didSet { persistStyle() }
    }
    var transparency: Double = 0.58 {
        didSet { persistNumber(transparency, key: PrefKey.transparency, range: 0.15...0.85) }
    }
    /// Border comet glow on the ring style. Default on; pause when panel closed or toggle off.
    var flowGlowEnabled = true {
        didSet {
            guard !loading else { return }
            Prefs.store.set(flowGlowEnabled, forKey: PrefKey.flowGlowEnabled)
            onContentChange?()
        }
    }
    var refreshSeconds: Double = 2 {
        didSet { persistNumber(refreshSeconds, key: PrefKey.refreshSeconds, range: 1...15) }
    }
    var autoUpdate = false {
        didSet {
            guard !loading else { return }
            Prefs.store.set(autoUpdate, forKey: PrefKey.autoUpdate)
        }
    }
    var launchAtLogin = false

    var menuTitle: String {
        guard let cpu = snapshot.cpuPercent else { return "…" }
        if let temp = snapshot.temperatureC {
            return "\(Int(cpu.rounded()))% \(Int(temp.rounded()))°"
        }
        return "\(Int(cpu.rounded()))%"
    }

    var versionText: String { UpdateChecker.localVersion }

    var onMenuTitle: ((String) -> Void)?
    var onContentChange: (() -> Void)?

    private let engine = SampleEngine()
    private var loop: Task<Void, Never>?
    private var loading = true
    private var history: [Double] = []
    private var junkHits: [JunkHit] = []
    private var scanGate: ScanGate?
    private var releasing = false
    private var releaseWatch: DispatchSourceFileSystemObject?
    private var lastWidgetReload = Date.distantPast
    @ObservationIgnored private var status: StatusItemController?

    private init() {
        load()
        loading = false
    }

    func start(status: StatusItemController) {
        self.status = status
        status.install(model: self)
        watchReleaseRequests()
        loop?.cancel()
        loop = Task { [engine] in
            await engine.prepare()
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled {
                let open = await MainActor.run { AppModel.shared.panelOpen }
                let seconds = await MainActor.run { AppModel.shared.refreshSeconds }
                let sample = await engine.sample(includeTopApps: open)
                await MainActor.run { AppModel.shared.apply(sample) }
                let wait = open ? seconds : max(seconds, 10)
                try? await Task.sleep(for: .seconds(wait))
            }
        }
        consumeReleaseRequest()
        maybeAutoUpdate()
    }

    func panelOpened() {
        panelOpen = true
        scanJunk()
        Task {
            let sample = await engine.sample(includeTopApps: true)
            apply(sample)
        }
    }

    func panelClosed() {
        panelOpen = false
        scanGate?.cancel()
        topApps = []
    }

    func scanJunk() {
        scanGate?.cancel()
        let gate = ScanGate()
        scanGate = gate
        junkState = .scanning
        Task.detached(priority: .utility) { [gate] in
            let hits = JunkScanner.scan(stopped: { gate.isCancelled })
            let total = hits.reduce(UInt64(0)) { $0 + $1.bytes }
            await MainActor.run {
                guard !gate.isCancelled else { return }
                AppModel.shared.finishScan(hits, total: total)
            }
        }
    }

    func cleanJunk() {
        guard case .ready = junkState, !junkHits.isEmpty else { return }
        let paths = junkHits.map(\.path)
        junkState = .cleaning
        Task.detached(priority: .utility) {
            _ = JunkScanner.trash(paths)
            await MainActor.run {
                AppModel.shared.scanJunk()
            }
        }
    }

    @ObservationIgnored private var settingsWindow: NSWindow?

    func showSettings() {
        status?.close()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "柠檬设置"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(model: .shared))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    func quit() {
        NSApp.terminate(nil)
    }

    func openQingling() {
        status?.close()
        if let url = URL(string: "qingling://clean"), NSWorkspace.shared.open(url) {
            return
        }
        let app = URL(fileURLWithPath: "/Applications/Qingling.app")
        guard FileManager.default.fileExists(atPath: app.path) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }


    func forceQuit(_ app: MemoryApp) {
        let pid = app.pid
        guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier else { return }
        if let running = NSRunningApplication(processIdentifier: pid) {
            if !running.forceTerminate() {
                kill(pid, SIGKILL)
            }
        } else {
            kill(pid, SIGKILL)
        }
        topApps.removeAll { $0.pid == pid }
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            let sample = await engine.sample(includeTopApps: panelOpen)
            apply(sample)
        }
    }


    func releaseMemory() {
        guard !releasing else { return }
        releasing = true
        updateMessage = "正在释放…"
        Task {
            let ok = await Task.detached(priority: .userInitiated) {
                MemoryRelease.purge()
            }.value
            releasing = false
            updateMessage = ok ? "已请求系统释放缓存" : "释放没有完成"
            let sample = await engine.sample(includeTopApps: panelOpen)
            apply(sample)
            WidgetCenter.shared.reloadAllTimelines()
            lastWidgetReload = Date()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            let status = SMAppService.mainApp.status
            launchAtLogin = status == .enabled
            launchNote = status == .requiresApproval ? "请在系统设置的登录项里允许柠檬" : ""
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchNote = "登录项未能更改。如果柠檬还在磁盘映像里，先把它放到“应用程序”。"
        }
    }

    func checkForUpdates() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        updateMessage = "正在检查…"
        updateURL = nil
        Task {
            let result = await UpdateChecker.check()
            checkingUpdate = false
            Prefs.store.set(Date(), forKey: PrefKey.lastUpdateCheck)
            switch result {
            case .upToDate(let version):
                updateMessage = "已是最新版本 \(version)"
                updateURL = nil
            case .available(let version, let url):
                updateMessage = "发现新版本 \(version)"
                updateURL = url
            case .nonePublished:
                updateMessage = "还没有可安装的发布版本"
                updateURL = nil
            case .failed(let message):
                updateMessage = message
                updateURL = nil
            }
        }
    }

    private func finishScan(_ hits: [JunkHit], total: UInt64) {
        junkHits = hits
        junkState = .ready(total)
        onContentChange?()
    }

    private func apply(_ sample: Sample) {
        if let cpu = sample.cpuPercent {
            history.append(cpu)
            if history.count > 32 {
                history.removeFirst(history.count - 32)
            }
        }
        let steady: Bool? = {
            guard history.count >= 20 else { return nil }
            let window = history.suffix(30)
            let average = window.reduce(0, +) / Double(window.count)
            let variance = window.reduce(0) { $0 + ($1 - average) * ($1 - average) } / Double(window.count)
            return variance < 36
        }()
        snapshot = MetricsSnapshot(
            cpuPercent: sample.cpuPercent ?? snapshot.cpuPercent,
            temperatureC: sample.temperatureC,
            fanRPM: sample.fanRPM,
            memoryUsed: sample.memoryUsed,
            memoryTotal: sample.memoryTotal,
            diskFree: sample.diskFree,
            diskTotal: sample.diskTotal,
            netDown: sample.netDown,
            netUp: sample.netUp,
            steady: steady,
            sensorReady: sample.sensorReady,
            cpuHistory: history,
            style: style.rawValue,
            updated: Date()
        )
        topApps = panelOpen ? TopMemory.names(for: sample.top) : []
        SnapshotStore.save(snapshot)
        onMenuTitle?(menuTitle)
        onContentChange?()
        let now = Date()
        if now.timeIntervalSince(lastWidgetReload) > 90 {
            lastWidgetReload = now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func load() {
        if let raw = Prefs.store.string(forKey: PrefKey.style), let stored = MonitorStyle(rawValue: raw) {
            style = stored
        }
        if Prefs.store.object(forKey: PrefKey.transparency) != nil {
            transparency = min(0.85, max(0.15, Prefs.store.double(forKey: PrefKey.transparency)))
        }
        if Prefs.store.object(forKey: PrefKey.flowGlowEnabled) != nil {
            flowGlowEnabled = Prefs.store.bool(forKey: PrefKey.flowGlowEnabled)
        }
        if Prefs.store.object(forKey: PrefKey.refreshSeconds) != nil {
            let stored = Prefs.store.double(forKey: PrefKey.refreshSeconds)
            if stored > 0 {
                refreshSeconds = min(15, max(1, stored))
            }
        }
        autoUpdate = Prefs.store.bool(forKey: PrefKey.autoUpdate)
        launchAtLogin = SMAppService.mainApp.status == .enabled
        snapshot.style = style.rawValue
    }

    private func persistStyle() {
        guard !loading else { return }
        Prefs.store.set(style.rawValue, forKey: PrefKey.style)
        snapshot.style = style.rawValue
        SnapshotStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        lastWidgetReload = Date()
        onContentChange?()
    }

    private func persistNumber(_ value: Double, key: String, range: ClosedRange<Double>) {
        guard !loading else { return }
        let clamped = min(range.upperBound, max(range.lowerBound, value))
        Prefs.store.set(clamped, forKey: key)
    }

    private func maybeAutoUpdate() {
        guard autoUpdate else { return }
        let last = Prefs.store.object(forKey: PrefKey.lastUpdateCheck) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 24 * 60 * 60 else { return }
        checkForUpdates()
    }

    private var releaseWatches: [DispatchSourceFileSystemObject] = []

    private func watchReleaseRequests() {
        ReleaseBridge.onRequest = {
            AppModel.shared.consumeReleaseRequest()
        }
        guard releaseWatches.isEmpty else { return }
        let fm = FileManager.default
        for dir in SnapshotStore.releaseDirectories() {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: .write,
                queue: .main
            )
            source.setEventHandler {
                // Snapshot writes also touch these directories. Only release when
                // release.request is actually present; takeReleaseRequest does not
                // create files, so this handler cannot retrigger itself.
                AppModel.shared.consumeReleaseRequest()
            }
            source.setCancelHandler {
                close(fd)
            }
            source.resume()
            releaseWatches.append(source)
        }
        releaseWatch = releaseWatches.first
    }

    private func consumeReleaseRequest() {
        guard SnapshotStore.takeReleaseRequest() else { return }
        releaseMemory()
    }
}

private final class ScanGate: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}
