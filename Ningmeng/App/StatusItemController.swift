import AppKit
import SwiftUI

@MainActor
final class StatusItemController: NSObject {
    private var item: NSStatusItem?
    private var panel: NSPanel?
    private var host: NSHostingView<PanelView>?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private weak var model: AppModel?

    func install(model: AppModel) {
        self.model = model
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        if let button = item.button {
            let image = NSImage(named: "MenuBarIcon")
            image?.isTemplate = true
            image?.size = NSSize(width: 16, height: 16)
            button.image = image
            button.imagePosition = .imageLeft
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = " …"
            button.target = self
            button.action = #selector(toggle)
            button.setAccessibilityLabel("柠檬")
        }
        model.onMenuTitle = { [weak self] title in
            self?.item?.button?.title = " " + title
            self?.item?.button?.setAccessibilityLabel("柠檬 \(title)")
        }
        model.onContentChange = { [weak self] in
            DispatchQueue.main.async { self?.syncSize() }
        }
    }

    @objc private func toggle() {
        if panel?.isVisible == true {
            close()
        } else {
            open()
        }
    }

    func open() {
        let panel = ensurePanel()
        syncSize()
        position(panel)
        panel.orderFrontRegardless()
        item?.button?.state = .on
        installMonitors()
        model?.panelOpened()
        DispatchQueue.main.async { self.syncSize() }
    }

    func close() {
        panel?.orderOut(nil)
        item?.button?.state = .off
        removeMonitors()
        model?.panelClosed()
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 480),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Do not use WindowServer's alpha-mask shadow: it traces the outer alpha
        // contour of FlowGlowOverlay's soft halo into a hard grey outline ring.
        // PanelChrome draws its own drop shadow around the rounded panel instead.
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        let host = NSHostingView(rootView: PanelView(model: .shared))
        host.sizingOptions = [.preferredContentSize]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host
        self.panel = panel
        self.host = host
        return panel
    }

    private func syncSize() {
        guard let host, let panel, panel.isVisible || host.window != nil else { return }
        host.layoutSubtreeIfNeeded()
        var size = host.fittingSize
        if size.height < 200 {
            size.height = host.intrinsicContentSize.height
        }
        // Panel content is 360 pt wide; FlowGlowOverlay.outset is transparent
        // margin on each side so the outward halo is not clipped by the window.
        let width: CGFloat = 360 + FlowGlowOverlay.outset * 2
        let height = min(900 + FlowGlowOverlay.outset * 2, max(240, size.height))
        if abs(panel.frame.width - width) > 1 || abs(panel.frame.height - height) > 1 {
            panel.setContentSize(NSSize(width: width, height: height))
            position(panel)
        }
    }

    private func position(_ panel: NSPanel) {
        guard let button = item?.button, let window = button.window else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let size = panel.frame.size
        var x = rect.midX - size.width / 2
        let y = rect.minY - size.height - 6
        if let screen = window.screen?.visibleFrame {
            x = min(max(x, screen.minX + 8), screen.maxX - size.width - 8)
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func installMonitors() {
        removeMonitors()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor in self?.close() }
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }
}
