import Foundation

final class ScanGate: @unchecked Sendable {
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

final class ScanCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var files = 0
    private var label = ""

    func add(_ count: Int) {
        lock.lock()
        files += count
        lock.unlock()
    }

    func setLabel(_ text: String) {
        lock.lock()
        label = text
        lock.unlock()
    }

    var fileCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return files
    }

    func snapshot() -> (String, Int) {
        lock.lock()
        defer { lock.unlock() }
        return (label, files)
    }
}
