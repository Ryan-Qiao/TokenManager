import AppKit
import SwiftUI

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class WindowManager: NSObject {
    private let appState: AppState
    private var statusItem: NSStatusItem?
    private var mainPanel: FloatingPanel?
    private var capsulePanel: FloatingPanel?
    nonisolated(unsafe) private var outsideClickMonitor: Any?

    private let panelSize = NSSize(width: 556, height: 660)
    private let capsuleSize = NSSize(width: 280, height: 36)

    init(appState: AppState) {
        self.appState = appState
        super.init()

        appState.onPinChanged = { [weak self] pinned in
            self?.applyPinBehavior(pinned)
        }
        appState.onTogglePanelRequested = { [weak self] in
            self?.toggleMainPanel()
        }
        appState.onCollapsePanelRequested = { [weak self] in
            self?.hideMainPanel()
        }
        appState.onCapsuleSummaryChanged = { [weak self] in
            self?.updateStatusItemTitle()
        }
    }

    func setup() {
        setupStatusItem()
        setupCapsulePanel()
        setupMainPanel()
        installOutsideClickMonitor()
        showMainPanel()
        updateStatusItemTitle()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    private func updateStatusItemTitle() {
        guard let button = statusItem?.button else { return }
        if let snap = appState.capsuleTargetSnapshot {
            let symbolName = snap.health.isHealthy ? "circle.fill" : "exclamationmark.triangle.fill"
            let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .bold)
            if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "TokenManager")?.withSymbolConfiguration(config) {
                image.isTemplate = false
                button.image = tintedImage(image, color: nsStatusColor(for: snap))
            }
            button.title = snap.health.isHealthy ? " \(snap.heroValueText)" : " !"
        } else {
            button.title = " TM"
        }
    }

    private func nsStatusColor(for snap: AgentUsageSnapshot) -> NSColor {
        if !snap.health.isHealthy {
            return NSColor.systemOrange
        }
        if snap.remainingPercent <= 20 {
            return NSColor.systemRed
        } else if snap.remainingPercent <= 50 {
            return NSColor.systemYellow
        }
        return NSColor.systemGreen
    }

    private func tintedImage(_ image: NSImage, color: NSColor) -> NSImage {
        let copy = image.copy() as! NSImage
        copy.lockFocus()
        color.set()
        let rect = NSRect(origin: .zero, size: copy.size)
        rect.fill(using: .sourceAtop)
        copy.unlockFocus()
        copy.isTemplate = false
        return copy
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            toggleMainPanel()
            return
        }
        if event.type == .rightMouseUp {
            showStatusContextMenu()
        } else {
            toggleMainPanel()
        }
    }

    private func showStatusContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: appState.isPanelVisible ? "收起至悬浮胶囊" : "展开用量面板", action: #selector(menuTogglePanel), keyEquivalent: "")
        menu.addItem(withTitle: "立即刷新", action: #selector(menuRefreshAll), keyEquivalent: "r")
        let pinItem = NSMenuItem(title: appState.isPinned ? "取消置顶" : "置顶面板", action: #selector(menuTogglePin), keyEquivalent: "")
        menu.addItem(pinItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "偏好设置…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 TokenManager", action: #selector(menuQuit), keyEquivalent: "q")

        for item in menu.items {
            item.target = self
        }
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuTogglePanel() { toggleMainPanel() }
    @objc private func menuRefreshAll() { Task { await appState.refreshAll() } }
    @objc private func menuTogglePin() { appState.isPinned.toggle() }
    @objc private func menuOpenSettings() {
        showMainPanel()
        appState.isSettingsPresented = true
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func setupCapsulePanel() {
        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: capsuleSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false

        let hosting = NSHostingView(rootView: CapsuleView(appState: appState))
        hosting.frame = NSRect(origin: .zero, size: capsuleSize)
        panel.contentView = hosting
        self.capsulePanel = panel
        positionPanelsNearStatusItem(panelVisible: true)
        panel.orderFrontRegardless()
    }

    private func setupMainPanel() {
        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false

        let hosting = NSHostingView(rootView: MainPanelView(appState: appState))
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        panel.contentView = hosting
        self.mainPanel = panel
        positionPanelsNearStatusItem(panelVisible: true)
    }

    private func positionPanelsNearStatusItem(panelVisible: Bool) {
        let statusFrame = statusItem?.button?.window?.frame
        let targetScreen = NSScreen.screens.first { screen in
            guard let statusFrame else { return false }
            return screen.frame.contains(NSPoint(x: statusFrame.midX, y: statusFrame.midY))
        } ?? NSScreen.main
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let topAnchorY: CGFloat = {
            if let statusFrame {
                return min(statusFrame.minY, visibleFrame.maxY) - 8
            }
            return visibleFrame.maxY - 8
        }()

        let anchorRightX: CGFloat = {
            if let statusFrame {
                return min(statusFrame.maxX + 16, visibleFrame.maxX - 12)
            }
            return visibleFrame.maxX - 14
        }()

        let panelX = max(visibleFrame.minX + 12, anchorRightX - panelSize.width)
        let panelY = max(visibleFrame.minY + capsuleSize.height + 24, topAnchorY - panelSize.height)
        mainPanel?.setFrame(NSRect(origin: NSPoint(x: panelX, y: panelY), size: panelSize), display: true)

        if let capsulePanel {
            let capX: CGFloat
            let capY: CGFloat
            if panelVisible {
                capX = panelX + (panelSize.width - capsuleSize.width) / 2
                capY = max(visibleFrame.minY + 12, panelY - capsuleSize.height - 10)
            } else {
                capX = max(visibleFrame.minX + 12, anchorRightX - capsuleSize.width)
                capY = topAnchorY - capsuleSize.height
            }
            capsulePanel.setFrame(NSRect(origin: NSPoint(x: capX, y: capY), size: capsuleSize), display: true)
        }
    }

    func toggleMainPanel() {
        if appState.isPanelVisible {
            hideMainPanel()
        } else {
            showMainPanel()
        }
    }

    func showMainPanel() {
        guard let mainPanel else { return }
        positionPanelsNearStatusItem(panelVisible: true)
        mainPanel.alphaValue = 0
        mainPanel.orderFrontRegardless()
        mainPanel.makeKey()
        appState.isPanelVisible = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            mainPanel.animator().alphaValue = 1
        }
    }

    func hideMainPanel() {
        guard let mainPanel, appState.isPanelVisible else { return }
        appState.isPanelVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            mainPanel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                if !self.appState.isPanelVisible {
                    mainPanel.orderOut(nil)
                    self.positionPanelsNearStatusItem(panelVisible: false)
                }
            }
        })
    }

    private func applyPinBehavior(_ pinned: Bool) {
        mainPanel?.level = pinned ? .statusBar : .floating
    }

    private func installOutsideClickMonitor() {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.appState.isPanelVisible, !self.appState.isPinned else { return }
                let mouseLoc = NSEvent.mouseLocation
                if let mainFrame = self.mainPanel?.frame, mainFrame.contains(mouseLoc) {
                    return
                }
                if let capFrame = self.capsulePanel?.frame, capFrame.contains(mouseLoc) {
                    return
                }
                self.hideMainPanel()
            }
        }
    }

    deinit {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
