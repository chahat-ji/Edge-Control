import AppKit
import ApplicationServices
import SwiftUI

@main
struct EdgeControlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var live = LiveState.shared

    var body: some Scene {
        MenuBarExtra(isInserted: $settings.showMenuBarIcon) {
            MenuBarPanelView(
                settings: settings,
                live: live,
                updater: appDelegate.updater,
                onRefreshPermissions: { appDelegate.checkAccessibility(prompt: true) },
                onRefreshLevels: { appDelegate.refreshLevels() },
                onOpenLoginSettings: { appDelegate.setOpenAtLogin($0) }
            )
            .preferredColorScheme(settings.appearanceMode.colorScheme)
        } label: {
            Image(systemName: live.accessibilityGranted ? "rectangle.inset.filled" : "rectangle.badge.exclamationmark")
                .accessibilityLabel("Edge Control")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private let live = LiveState.shared
    private let cursorLocker = CursorLocker()
    private let system = SystemController.shared
    private let hud = EdgeHUDController()
    let updater = UpdateChecker()

    private lazy var gestureEngine = GestureEngine(
        settings: settings,
        cursorLocker: cursorLocker,
        system: system,
        live: live,
        hud: hud
    )

    private var bridge: MultitouchBridge?
    private var wakeObserver: NSObjectProtocol?
    private var controlWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        checkAccessibility(prompt: true)
        refreshLevels()
        startTrackpadTracking()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.bridge?.restart()
            self?.refreshLevels()
        }

        if settings.autoCheckUpdates && !settings.updateRepoSlug.trimmingCharacters(in: .whitespaces).isEmpty {
            Task { await updater.checkForUpdates(repoSlug: settings.updateRepoSlug, silent: true) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControlWindow()
        return true
    }

    func showControlWindow() {
        if let window = controlWindow {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let content = MenuBarPanelView(
            settings: settings,
            live: live,
            updater: updater,
            onRefreshPermissions: { [weak self] in self?.checkAccessibility(prompt: true) },
            onRefreshLevels: { [weak self] in self?.refreshLevels() },
            onOpenLoginSettings: { [weak self] in self?.setOpenAtLogin($0) }
        )
        .preferredColorScheme(settings.appearanceMode.colorScheme)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 336, height: 540),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Edge Control"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        let host = NSHostingView(rootView: content)
        host.wantsLayer = true
        host.layer?.cornerRadius = 22
        host.layer?.masksToBounds = true
        window.contentView = host
        controlWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        cursorLocker.unlock()
        bridge?.stop()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    func checkAccessibility(prompt: Bool) {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.async {
            self.live.accessibilityGranted = trusted
        }
    }

    func refreshLevels() {
        let vol = system.readVolume()
        let muted = system.readMuted()
        let bri = system.readBrightness()
        let key = system.readKeyLight()

        DispatchQueue.main.async {
            self.live.volumeLevel = vol
            self.live.isMuted = muted
            self.live.brightnessLevel = bri
            if let key {
                self.live.keyLightLevel = key
                self.live.keyLightAvailable = true
            } else {
                self.live.keyLightAvailable = false
            }
        }
    }

    func setOpenAtLogin(_ enabled: Bool) {
        let ok = LoginItemHelper.setEnabled(enabled)
        if !ok {
            DispatchQueue.main.async {
                self.settings.openAtLogin = LoginItemHelper.isEnabled
            }
        }
    }

    private func startTrackpadTracking() {
        let mt = MultitouchBridge { [weak self] touches, count in
            self?.gestureEngine.processFrame(touches: touches, count: count)
        }
        bridge = mt
        let started = mt.start()
        DispatchQueue.main.async {
            self.live.connectedTrackpadCount = started
        }
    }
}
