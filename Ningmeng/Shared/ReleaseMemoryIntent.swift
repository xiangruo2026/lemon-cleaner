import AppIntents
import Darwin
import Foundation

struct ReleaseMemoryIntent: AppIntent {
    static var title: LocalizedStringResource = "释放内存"
    static var description = IntentDescription("让柠檬请求系统交还磁盘缓存。")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        SnapshotStore.requestRelease()
        notify_post(NingmengNotify.releaseMemory)
        return .result()
    }
}
