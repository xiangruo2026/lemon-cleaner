import AppIntents
import Foundation

enum ReleaseBridge {
    @MainActor static var onRequest: (() -> Void)?
}

struct ReleaseMemoryIntent: AppIntent {
    static var title: LocalizedStringResource = "释放内存"
    static var description = IntentDescription("让柠檬请求系统交还磁盘缓存。")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        SnapshotStore.requestRelease()
        await MainActor.run {
            ReleaseBridge.onRequest?()
        }
        return .result()
    }
}
