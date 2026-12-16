import Foundation

struct VolumeInfo: Identifiable, Sendable, Hashable {
    var name: String
    var root: URL
    var available: UInt64
    var total: UInt64
    var id: String { root.path }
}

struct SpaceNode: Identifiable, Sendable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var url: URL
    var bytes: UInt64
    var isDirectory: Bool
    var isPackage: Bool
    var synthetic: Bool = false
}

struct SpaceCrumb: Identifiable, Hashable {
    var title: String
    var url: URL
    var id: String { url.path }
}
