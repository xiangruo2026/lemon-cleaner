import AppKit
import SwiftUI

@main
struct NingmengApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            SettingsView(model: .shared)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = StatusItemController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppModel.shared.start(status: status)
    }

    func applicationWillTerminate(_ notification: Notification) {
        nm_smc_close()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
