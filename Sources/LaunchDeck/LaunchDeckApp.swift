import AppKit
import Foundation

private let toggleNotificationName = Notification.Name("com.launchdeck.app.toggle")

@main
@MainActor
final class LaunchDeckApp: NSObject, NSApplicationDelegate {
    private var store: DeckStore!
    private var panelController: FloatingPanelController!
    private var directoryWatcher: AppDirectoryWatcher!
    private var statusItem: NSStatusItem?

    static func main() {
        // If another instance is already running, ask it to toggle its panel and exit
        let bundleID = Bundle.main.bundleIdentifier ?? "com.launchdeck.app"
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if !running.isEmpty {
            DistributedNotificationCenter.default().postNotificationName(
                toggleNotificationName,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            return
        }

        let app = NSApplication.shared
        let delegate = LaunchDeckApp()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = DeckStore()
        applyActivationPolicy(showDockIcon: store.settings.showDockIcon)

        panelController = FloatingPanelController(
            store: store,
            multitouchStatusProvider: { MultitouchManager.shared.statusSnapshot() },
            onRequestSettingsReload: { [weak self] in
                self?.applyRuntimeSettings()
            }
        )

        store.onSettingsChanged = { [weak self] _ in
            self?.applyRuntimeSettings()
        }

        setupDirectoryWatcher()
        applyRuntimeSettings()

        // Listen for second-launch toggle notifications
        DistributedNotificationCenter.default().addObserver(
            forName: toggleNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.panelController.toggle()
            }
        }

        // If launched manually (not from LaunchAgent --background), show the panel right away
        let launchedInBackground = CommandLine.arguments.contains("--background")
        if !launchedInBackground {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.panelController.show()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.toggle()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        MultitouchManager.shared.stop()
        HotKeyManager.shared.unregister()
        directoryWatcher?.stop()
    }

    // MARK: - Setup

    private func updateStatusItem(visible: Bool) {
        if visible {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            if let button = item.button {
                let image = NSImage(systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "LaunchDeck")
                image?.isTemplate = true
                button.image = image
                button.toolTip = "LaunchDeck（左键打开应用台，右键显示菜单）"
                button.target = self
                button.action = #selector(handleStatusItemClick(_:))
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            statusItem = item
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            panelController.toggle()
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusMenu(from: sender)
        } else {
            panelController.toggle()
        }
    }

    private func showStatusMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()

        let toggleItem = NSMenuItem(
            title: panelController.isVisible ? "收起 LaunchDeck" : "打开 LaunchDeck",
            action: #selector(menuTogglePanel),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        let settingsItem = NSMenuItem(
            title: "已隐藏应用与偏好设置…",
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let rescanItem = NSMenuItem(
            title: "重新扫描应用",
            action: #selector(menuRescanApps),
            keyEquivalent: "r"
        )
        rescanItem.target = self
        menu.addItem(rescanItem)

        let loginItem = NSMenuItem(
            title: "开机自动启动",
            action: #selector(menuToggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = LaunchAtLoginManager.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 LaunchDeck",
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuTogglePanel() {
        panelController.toggle()
    }

    @objc private func menuOpenSettings() {
        panelController.show(openSettings: true)
    }

    @objc private func menuRescanApps() {
        store.rescanApps()
    }

    @objc private func menuToggleLaunchAtLogin() {
        LaunchAtLoginManager.setEnabled(!LaunchAtLoginManager.isEnabled)
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func setupDirectoryWatcher() {
        directoryWatcher = AppDirectoryWatcher { [weak self] in
            Task { @MainActor in
                self?.store.rescanApps()
            }
        }
        directoryWatcher.start()
    }

    private func applyRuntimeSettings() {
        let settings = store.settings
        applyActivationPolicy(showDockIcon: settings.showDockIcon)
        updateStatusItem(visible: settings.showMenuBarIcon)

        MultitouchManager.shared.configure(
            enabled: settings.fourFingerPinchEnabled,
            sensitivity: settings.pinchSensitivity,
            fingerMode: settings.pinchFingerMode,
            onPinchIn: { [weak self] in
                Task { @MainActor in
                    self?.panelController.toggle()
                }
            },
            onPinchOut: { [weak self] in
                Task { @MainActor in
                    guard let self, self.panelController.isVisible else { return }
                    self.panelController.hide()
                }
            }
        )

        HotKeyManager.shared.configure(
            enabled: settings.hotKeyEnabled,
            preset: settings.hotKeyPreset
        ) { [weak self] in
            Task { @MainActor in
                self?.panelController.toggle()
            }
        }
    }

    private func applyActivationPolicy(showDockIcon: Bool) {
        let desired: NSApplication.ActivationPolicy = showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != desired {
            NSApp.setActivationPolicy(desired)
        }
    }
}
