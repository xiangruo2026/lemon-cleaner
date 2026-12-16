import Foundation

enum CleanPolicy: String, Sendable {
    case recommend
    case caution
    case admin
}

struct CleanDetail: Identifiable, Sendable {
    var path: String
    var bytes: UInt64
    var id: String { path }
}

struct CleanItem: Identifiable, Sendable {
    var id: String
    var title: String
    var displayPath: String
    var bytes: UInt64
    var policy: CleanPolicy
    var selected: Bool
    var enabled: Bool
    var note: String
    var targets: [String]
    var details: [CleanDetail]
    var expanded: Bool = false
    var purpose: TrashPurpose = .junk
}

struct CleanGroup: Identifiable, Sendable {
    var id: String
    var title: String
    var expanded: Bool = true
    var items: [CleanItem]

    var bytes: UInt64 { items.reduce(0) { $0 + $1.bytes } }
}

struct CleanReport: Sendable {
    var groups: [CleanGroup]
    var files: Int
    var error: String?
}

struct CleanSkip: Identifiable, Sendable {
    var path: String
    var message: String
    var id: String { path + message }
}

struct CleanOutcome: Sendable {
    var movedBytes: UInt64
    var movedCount: Int
    var skipped: [CleanSkip]
}

enum SelectionMark {
    case on, off, mixed, none
}
