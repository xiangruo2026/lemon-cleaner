import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class SpaceModel {
    var volumes: [VolumeInfo] = []
    var volumeID = ""
    var nodes: [SpaceNode] = []
    var crumbs: [SpaceCrumb] = []
    var current: URL?
    var selectedID: String?
    var scanning = false
    var scanLabel = ""
    var loaded = false
    private var gate: ScanGate?
    private var hiddenSmall: [SpaceNode] = []

    var volume: VolumeInfo? { volumes.first { $0.id == volumeID } }

    var selected: SpaceNode? { nodes.first { $0.id == selectedID } }

    func scanIfNeeded() {
        guard !loaded else { return }
        reloadVolumes(keepPlace: false)
    }

    func reloadVolumes(keepPlace: Bool) {
        volumes = SpaceScanner.volumes()
        if volume == nil {
            let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().standardizedFileURL.path
            let best = volumes.max { lhs, rhs in
                Self.volumeScore(lhs, home: home) < Self.volumeScore(rhs, home: home)
            }
            volumeID = best?.id ?? ""
        }
        if !keepPlace {
            openHome()
        }
        loaded = true
    }

    func chooseVolume(_ id: String) {
        volumeID = id
        openHome()
    }

    func rescan() {
        guard let current else { return }
        load(current)
    }

    func open(_ node: SpaceNode) {
        guard node.isDirectory, !node.synthetic else {
            if node.synthetic { showOther() }
            return
        }
        load(node.url)
    }

    func openCrumb(_ crumb: SpaceCrumb) {
        load(crumb.url)
    }

    func revealSelection() {
        guard let selected, !selected.synthetic else { return }
        NSWorkspace.shared.activateFileViewerSelecting([selected.url])
    }

    private static func volumeScore(_ volume: VolumeInfo, home: String) -> Int {
        let root = volume.root.resolvingSymlinksInPath().standardizedFileURL.path
        if root == "/" { return home.hasPrefix("/") ? 1 : 0 }
        if home == root || home.hasPrefix(root + "/") { return root.count }
        return 0
    }

    private func openHome() {
        guard let volume else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let root = volume.root.standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        let start = homePath.hasPrefix(root) ? home : volume.root
        load(start)
    }

    private func showOther() {
        guard !hiddenSmall.isEmpty else { return }
        nodes = hiddenSmall
        hiddenSmall = []
        selectedID = nil
    }

    private func load(_ url: URL) {
        gate?.cancel()
        let gate = ScanGate()
        self.gate = gate
        let counter = ScanCounter()
        scanning = true
        selectedID = nil
        current = url
        if let volume {
            crumbs = SpaceScanner.crumbs(url: url, volume: volume)
        }
        Task {
            let ticker = Task { @MainActor in
                while !Task.isCancelled {
                    let snap = counter.snapshot()
                    if !snap.0.isEmpty { self.scanLabel = snap.0 }
                    try? await Task.sleep(for: .milliseconds(400))
                }
            }
            let children = await Task.detached(priority: .utility) {
                SpaceScanner.children(of: url, counter: counter, stopped: { gate.isCancelled })
            }.value
            ticker.cancel()
            guard !gate.isCancelled else { return }
            hiddenSmall = []
            nodes = grouped(children)
            scanning = false
        }
    }

    private func grouped(_ children: [SpaceNode]) -> [SpaceNode] {
        guard children.count > 8 else { return children }
        let total = children.reduce(UInt64(0)) { $0 + $1.bytes }
        guard total > 0 else { return children }
        var large: [SpaceNode] = []
        var small: [SpaceNode] = []
        for node in children {
            if Double(node.bytes) / Double(total) < 0.015 {
                small.append(node)
            } else {
                large.append(node)
            }
        }
        guard small.count >= 2, large.count >= 1 else { return children }
        let bytes = small.reduce(UInt64(0)) { $0 + $1.bytes }
        hiddenSmall = small
        large.append(SpaceNode(
            id: "other",
            title: "其他",
            subtitle: "\(small.count) 项",
            url: current ?? URL(fileURLWithPath: "/"),
            bytes: bytes,
            isDirectory: true,
            isPackage: false,
            synthetic: true
        ))
        return large.sorted { $0.bytes > $1.bytes }
    }
}
