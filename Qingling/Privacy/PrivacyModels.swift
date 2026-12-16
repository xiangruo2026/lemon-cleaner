import Foundation

struct PrivacyDatabase: Sendable {
    var path: String
    var statements: [String]
}

struct PrivacyCategory: Identifiable, Sendable {
    var id: String
    var title: String
    var detail: String
    var count: Int
    var selected: Bool
    var databases: [PrivacyDatabase]
    var files: [String]
    var plistResets: [String]
}

struct PrivacyBrowser: Identifiable, Sendable {
    var id: String
    var title: String
    var bundleID: String
    var expanded: Bool
    var note: String
    var categories: [PrivacyCategory]

    var count: Int { categories.reduce(0) { $0 + $1.count } }
}

struct PrivacyReport: Sendable {
    var browsers: [PrivacyBrowser]
}

struct PrivacyOutcome: Sendable {
    var removed: Int
    var skipped: [String]
    var backupFailed: Bool
}
