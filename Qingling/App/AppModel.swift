import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var page: AppPage = .clean
    var disk = VolumeStats.Snapshot(name: "Macintosh HD", available: 0, total: 0)
    var diskGranted = false
    var diskSkipped = false
    var autoUpdate = false
    var allowExternalOpen = true
    var updateMessage = "尚未检查"
    var updateURL: URL?
    var checkingUpdate = false

    let clean = CleanModel()
    let space = SpaceModel()
    let privacy = PrivacyModel()
    let uninstall = UninstallModel()
    let login = LoginItemModel()

    var versionText: String { UpdateChecker.localVersion }

    var showPermission: Bool {
        !diskGranted && !diskSkipped && (page == .clean || page == .space || page == .privacy)
    }

    var lastCleanText: String {
        guard let date = UserDefaults.standard.object(forKey: PrefKey.lastCleanDate) as? Date else {
            return "还没有清理过"
        }
        let bytes = UInt64(UserDefaults.standard.string(forKey: PrefKey.lastCleanBytes) ?? "") ?? 0
        return "上次清理：\(Format.day(date))，移入废纸篓 \(Format.bytes(bytes))"
    }

    private var didStart = false

    private init() {}

    func start() {
        guard !didStart else { return }
        didStart = true
        let defaults = UserDefaults.standard
        if defaults.object(forKey: PrefKey.allowExternalOpen) == nil {
            allowExternalOpen = true
        } else {
            allowExternalOpen = defaults.bool(forKey: PrefKey.allowExternalOpen)
        }
        autoUpdate = defaults.bool(forKey: PrefKey.autoUpdate)
        diskSkipped = defaults.bool(forKey: PrefKey.diskSkipped)
        refreshDisk()
        refreshDiskAccess()
        maybeAutoUpdate()
        Diagnostics.log("启动")
    }

    func refreshDisk() {
        disk = VolumeStats.home()
    }

    func refreshDiskAccess() {
        diskGranted = DiskAccess.isGranted()
    }

    func skipDiskAccess() {
        diskSkipped = true
        UserDefaults.standard.set(true, forKey: PrefKey.diskSkipped)
    }

    func setAutoUpdate(_ value: Bool) {
        autoUpdate = value
        UserDefaults.standard.set(value, forKey: PrefKey.autoUpdate)
    }

    func setAllowExternalOpen(_ value: Bool) {
        allowExternalOpen = value
        UserDefaults.standard.set(value, forKey: PrefKey.allowExternalOpen)
    }

    func open(url: URL) {
        guard allowExternalOpen else {
            Diagnostics.log("已忽略外部链接")
            return
        }
        guard let next = AppPage.from(url: url) else { return }
        page = next
        NSApp.activate()
    }

    func open(urls: [URL]) {
        guard let url = urls.first else { return }
        open(url: url)
    }

    func checkForUpdates() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        updateMessage = "正在检查…"
        updateURL = nil
        Task {
            let result = await UpdateChecker.check()
            checkingUpdate = false
            UserDefaults.standard.set(Date(), forKey: PrefKey.lastUpdateCheck)
            switch result {
            case .upToDate(let version):
                updateMessage = "已是最新版本 \(version)"
            case .available(let version, let url):
                updateMessage = "发现新版本 \(version)"
                updateURL = url
            case .nonePublished:
                updateMessage = "还没有青零的发布"
            case .failed(let text):
                updateMessage = text
            }
        }
    }

    func exportLog() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "青零诊断日志.txt"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? Diagnostics.exportText().write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func openTrash() {
        let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")
        NSWorkspace.shared.open(url)
    }

    private func maybeAutoUpdate() {
        guard autoUpdate else { return }
        let last = UserDefaults.standard.object(forKey: PrefKey.lastUpdateCheck) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 24 * 60 * 60 else { return }
        checkForUpdates()
    }
}
