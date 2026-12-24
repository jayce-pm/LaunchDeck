import AppKit
import SwiftUI

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

final class DeckPanel: NSPanel {
    var onEscapeKey: (() -> Bool)?
    var onArrowLeft: (() -> Bool)?
    var onArrowRight: (() -> Bool)?
    var onReturnKey: (() -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        if onEscapeKey?() == true {
            return
        }
        super.cancelOperation(sender)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: // Escape
            if onEscapeKey?() == true { return }
        case 123: // Left arrow
            if onArrowLeft?() == true { return }
        case 124: // Right arrow
            if onArrowRight?() == true { return }
        case 36, 76: // Return / Enter
            if onReturnKey?() == true { return }
        default:
            break
        }
        super.keyDown(with: event)
    }
}

@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    let panel: DeckPanel
    private let store: DeckStore
    private let multitouchStatusProvider: () -> MultitouchStatusSnapshot
    private let onRequestSettingsReload: () -> Void

    private var globalClickMonitor: Any?
    private var localScrollMonitor: Any?
    private var localKeyMonitor: Any?
    private var dragCleanupMonitor: Any?
    private var lastScrollPageSwitchTime: TimeInterval = 0
    private var swipeAxisHorizontal: Bool? = nil
    private var isShowingAnimation = false

    var isVisible: Bool {
        panel.isVisible && panel.alphaValue > 0.05
    }

    init(
        store: DeckStore,
        multitouchStatusProvider: @escaping () -> MultitouchStatusSnapshot,
        onRequestSettingsReload: @escaping () -> Void
    ) {
        self.store = store
        self.multitouchStatusProvider = multitouchStatusProvider
        self.onRequestSettingsReload = onRequestSettingsReload

        let initialRect = NSRect(x: 0, y: 0, width: 960, height: 640)
        self.panel = DeckPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        super.init()

        panel.delegate = self
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none

        let rootView = DeckRootView(
            store: store,
            multitouchStatusProvider: multitouchStatusProvider,
            onRequestSettingsReload: onRequestSettingsReload
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        setupKeyHandlers()
        store.onRequestDismiss = { [weak self] in
            self?.hide()
        }
    }

    private func setupKeyHandlers() {
        panel.onEscapeKey = { [weak self] in
            guard let self else { return false }
            if self.store.isSettingsPresented {
                withAnimation(.easeOut(duration: 0.16)) {
                    self.store.isSettingsPresented = false
                }
                return true
            }
            if self.store.isEditing {
                withAnimation(.easeOut(duration: 0.16)) {
                    self.store.isEditing = false
                    self.store.pruneEmptyPages()
                }
                return true
            }
            if !self.store.searchText.isEmpty {
                self.store.searchText = ""
                return true
            }
            self.hide()
            return true
        }

        panel.onArrowLeft = { [weak self] in
            guard let self else { return false }
            guard self.store.searchText.isEmpty, !self.store.isSettingsPresented else { return false }
            self.store.goToPreviousPage()
            return true
        }

        panel.onArrowRight = { [weak self] in
            guard let self else { return false }
            guard self.store.searchText.isEmpty, !self.store.isSettingsPresented else { return false }
            self.store.goToNextPage()
            return true
        }

        panel.onReturnKey = { [weak self] in
            guard let self else { return false }
            guard !self.store.searchText.isEmpty, !self.store.isSettingsPresented else { return false }
            let results = self.store.filteredSearchApps
            guard !results.isEmpty else { return false }
            let idx = min(max(0, self.store.selectedSearchIndex), results.count - 1)
            self.store.launchApp(results[idx])
            return true
        }
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show(openSettings: Bool = false) {
        if openSettings {
            store.isSettingsPresented = true
        }

        // Compute ideal centered frame on the screen where the mouse pointer currently resides
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let targetWidth = min(max(visibleFrame.width * 0.68, 860), 1080)
        let targetHeight = min(max(visibleFrame.height * 0.72, 580), 720)
        let originX = visibleFrame.midX - targetWidth / 2
        let originY = visibleFrame.midY - targetHeight / 2 + 12
        let targetFrame = NSRect(x: round(originX), y: round(originY), width: round(targetWidth), height: round(targetHeight))

        panel.setFrame(targetFrame, display: true)
        panel.alphaValue = 0

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        isShowingAnimation = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.isShowingAnimation = false
            }
        })

        installEventMonitors()
    }

    func hide() {
        guard panel.isVisible else { return }
        removeEventMonitors()

        store.searchText = ""
        store.selectedSearchIndex = 0
        store.isInteractiveSwiping = false
        store.pageSwipeOffset = 0
        if store.isEditing {
            store.isEditing = false
            store.pruneEmptyPages()
            store.saveState()
        }
        store.isSettingsPresented = false
        store.draggingAppID = nil

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel.orderOut(nil)
            }
        })
    }

    // MARK: - Event Monitors (Click Outside + Horizontal Trackpad Page Scroll)

    private func installEventMonitors() {
        removeEventMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isVisible, !self.isShowingAnimation else { return }
                let mouseLoc = NSEvent.mouseLocation
                if !self.panel.frame.contains(mouseLoc) {
                    self.hide()
                }
            }
        }

        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            guard self.isVisible,
                  self.store.searchText.isEmpty,
                  !self.store.isSettingsPresented,
                  self.store.pages.count > 1 else {
                return event
            }

            // While dragging an app icon, allow smooth horizontal scroll to flip pages
            if self.store.draggingAppID != nil {
                if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) * 1.2 && abs(event.scrollingDeltaX) >= 3 && event.momentumPhase == [] {
                    let now = ProcessInfo.processInfo.systemUptime
                    if now - self.lastScrollPageSwitchTime > 0.34 {
                        if event.scrollingDeltaX < 0 {
                            if self.store.currentPage < self.store.pages.count - 1 {
                                self.store.goToNextPage()
                            } else if self.store.pages.indices.contains(self.store.currentPage),
                                      self.store.pages[self.store.currentPage].count > 1 {
                                self.store.addEmptyPage()
                            }
                        } else {
                            self.store.goToPreviousPage()
                        }
                        self.lastScrollPageSwitchTime = now
                    }
                    return nil
                }
                return event
            }

            // Trackpad interactive two-finger horizontal swipe
            if event.hasPreciseScrollingDeltas {
                // Ignore inertial momentum after fingers lift
                if event.momentumPhase != [] {
                    return event
                }

                if event.phase == .began {
                    self.swipeAxisHorizontal = nil
                    self.store.isInteractiveSwiping = false
                }

                if event.phase == .began || event.phase == .changed {
                    let dx = event.scrollingDeltaX
                    let dy = event.scrollingDeltaY

                    if self.swipeAxisHorizontal == nil && (abs(dx) > 1.5 || abs(dy) > 1.5) {
                        self.swipeAxisHorizontal = abs(dx) > abs(dy) * 1.2
                    }

                    guard self.swipeAxisHorizontal == true else {
                        return event
                    }

                    self.store.isInteractiveSwiping = true
                    var nextOffset = self.store.pageSwipeOffset + dx * 1.15

                    // Gentle rubber-band resistance past first or last page
                    let atStart = self.store.currentPage == 0 && nextOffset > 0
                    let atEnd = self.store.currentPage >= self.store.pages.count - 1 && nextOffset < 0
                    if atStart || atEnd {
                        nextOffset = self.store.pageSwipeOffset + dx * 0.28
                    }
                    self.store.pageSwipeOffset = nextOffset
                    return nil
                }

                if event.phase == .ended || event.phase == .cancelled {
                    let wasHorizontal = (self.swipeAxisHorizontal == true)
                    self.swipeAxisHorizontal = nil

                    if wasHorizontal {
                        let offset = self.store.pageSwipeOffset
                        let threshold: CGFloat = 75
                        let targetPage: Int
                        if offset < -threshold && self.store.currentPage < self.store.pages.count - 1 {
                            targetPage = self.store.currentPage + 1
                        } else if offset > threshold && self.store.currentPage > 0 {
                            targetPage = self.store.currentPage - 1
                        } else {
                            targetPage = self.store.currentPage
                        }

                        self.store.isInteractiveSwiping = false
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            self.store.currentPage = targetPage
                            self.store.pageSwipeOffset = 0
                        }
                        return nil
                    }
                }

                return event
            }

            // Discrete horizontal scroll wheel (e.g. mouse tilt wheel)
            if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) * 1.2 && abs(event.scrollingDeltaX) >= 2 {
                let now = ProcessInfo.processInfo.systemUptime
                if now - self.lastScrollPageSwitchTime > 0.32 {
                    if event.scrollingDeltaX < 0 {
                        self.store.goToNextPage()
                    } else {
                        self.store.goToPreviousPage()
                    }
                    self.lastScrollPageSwitchTime = now
                }
            }

            return event
        }

        // Allow Left/Right arrow keys to flip pages even while dragging an app icon
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  self.isVisible,
                  self.store.draggingAppID != nil,
                  self.store.searchText.isEmpty,
                  !self.store.isSettingsPresented else {
                return event
            }
            if event.keyCode == 123 { // Left arrow
                self.store.goToPreviousPage()
                return nil
            } else if event.keyCode == 124 { // Right arrow
                if self.store.currentPage < self.store.pages.count - 1 {
                    self.store.goToNextPage()
                } else if self.store.pages.indices.contains(self.store.currentPage),
                          self.store.pages[self.store.currentPage].count > 1 {
                    self.store.addEmptyPage()
                }
                return nil
            }
            return event
        }

        // Safety cleanup if a drag is cancelled outside any drop target
        dragCleanupMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 380_000_000)
                guard let self, self.store.draggingAppID != nil else { return }
                if NSEvent.pressedMouseButtons & 1 == 0 {
                    self.store.draggingAppID = nil
                    if !self.store.isEditing && self.store.pages.contains(where: \.isEmpty) {
                        self.store.pruneEmptyPages()
                    }
                }
            }
        }
    }

    private func removeEventMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localScrollMonitor {
            NSEvent.removeMonitor(localScrollMonitor)
            self.localScrollMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let dragCleanupMonitor {
            NSEvent.removeMonitor(dragCleanupMonitor)
            self.dragCleanupMonitor = nil
        }
        swipeAxisHorizontal = nil
        store.isInteractiveSwiping = false
        store.pageSwipeOffset = 0
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        // Keep panel open if a SwiftUI context menu or popover is temporarily active
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.isVisible, !self.isShowingAnimation else { return }
            if !NSApp.isActive {
                self.hide()
            }
        }
    }
}
