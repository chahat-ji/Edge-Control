import AppKit
import ApplicationServices
import Combine
import SwiftUI

@main
enum MotionPadMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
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
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var controlWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var accessibilityGuideWindow: NSWindow?
    private var setupGuideWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var levelSyncTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMainMenu()
        checkAccessibility(prompt: false)
        refreshLevels()
        setupStatusItem()
        startTrackpadTracking()
        bindStateObservers()
        applyWindowAppearances()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshTrackpads()
            self?.refreshLevels()
        }

        reconcileOpenAtLogin()

        if !settings.didCompleteOnboarding {
            DispatchQueue.main.async { [weak self] in
                self?.showSetupGuide()
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.syncStatusItemVisibility()
                let buildID = AppSettings.currentBuildID
                if !AXIsProcessTrusted() && self.settings.lastSeenAccessibilityGuideBuild != buildID {
                    self.settings.lastSeenAccessibilityGuideBuild = buildID
                    self.live.showPostUpdateAccessibilityBanner = true
                }
                self.openMenuBarPopover()
            }
        }

        if settings.autoCheckUpdates {
            Task { await updater.checkForUpdates(silent: true) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !settings.didCompleteOnboarding {
            if let acc = accessibilityGuideWindow, acc.isVisible {
                acc.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                showSetupGuide()
            }
        } else if !settings.showMenuBarIcon {
            showControlWindow()
        } else {
            openMenuBarPopover()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopLevelSyncTimer()
        cursorLocker.unlock()
        system.stopSeekHelper()
        bridge?.stop()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    // MARK: - Native macOS Application Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 0. Application Menu ("Motion Pad")
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Motion Pad")
        appMenu.addItem(withTitle: "About Motion Pad", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsMenuAction(_:)), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        let updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkUpdatesMenuAction(_:)), keyEquivalent: "")
        updateItem.target = self
        appMenu.addItem(updateItem)

        appMenu.addItem(.separator())

        let toggleEnabledItem = NSMenuItem(title: "Pause Motion Pad", action: #selector(toggleEnabledMenuAction(_:)), keyEquivalent: "p")
        toggleEnabledItem.target = self
        appMenu.addItem(toggleEnabledItem)

        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Motion Pad", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Motion Pad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 1. Edit Menu (required for Copy/Paste in URL field & Preset Undo fallback)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        let undoItem = NSMenuItem(title: "Undo Preset Change", action: #selector(undoPresetMenuAction(_:)), keyEquivalent: "z")
        undoItem.target = self
        editMenu.addItem(undoItem)
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 2. Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(.separator())
        let controlWinItem = NSMenuItem(title: "Show Control Window", action: #selector(openControlWindowMenuAction(_:)), keyEquivalent: "")
        controlWinItem.target = self
        windowMenu.addItem(controlWinItem)
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        // 3. Help Menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        let setupGuideItem = NSMenuItem(title: "Interactive Setup Guide", action: #selector(openSetupGuideMenuAction(_:)), keyEquivalent: "")
        setupGuideItem.target = self
        helpMenu.addItem(setupGuideItem)

        let accGuideItem = NSMenuItem(title: "\(AppSettings.accessibilityPaneTitle) Guide", action: #selector(openAccessibilityGuideMenuAction(_:)), keyEquivalent: "")
        accGuideItem.target = self
        helpMenu.addItem(accGuideItem)
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
        NSApp.helpMenu = helpMenu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if live.isRecordingShortcut {
            return false
        }
        if menuItem.action == #selector(toggleEnabledMenuAction(_:)) {
            menuItem.title = settings.isEnabled ? "Pause Motion Pad" : "Resume Motion Pad"
            return true
        }
        if menuItem.action == #selector(undoPresetMenuAction(_:)) {
            if let undo = settings.lastPresetUndo {
                menuItem.title = "Undo Preset (\(undo.presetTitle))"
                return true
            }
            return false
        }
        return true
    }

    @objc private func openSettingsMenuAction(_ sender: AnyObject?) {
        showSettingsWindow()
    }

    @objc private func checkUpdatesMenuAction(_ sender: AnyObject?) {
        showSettingsWindow(tab: .updates)
        Task { await updater.checkForUpdates(silent: false) }
    }

    @objc private func toggleEnabledMenuAction(_ sender: AnyObject?) {
        settings.isEnabled.toggle()
        syncStatusItemAppearance()
    }

    @objc private func undoPresetMenuAction(_ sender: AnyObject?) {
        settings.undoLastPresetChange()
        system.performHaptic(settings.hapticStrength)
    }

    @objc private func openControlWindowMenuAction(_ sender: AnyObject?) {
        showControlWindow()
    }

    @objc private func openSetupGuideMenuAction(_ sender: AnyObject?) {
        showSetupGuide()
    }

    @objc private func openAccessibilityGuideMenuAction(_ sender: AnyObject?) {
        showAccessibilityGuide(isInitialSetup: false)
    }

    @objc private func selectPresetMenuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = EdgePreset(rawValue: raw) else { return }
        settings.applyPreset(preset)
        system.performHaptic(settings.hapticStrength)
    }

    // MARK: - Observers & Live Sync

    private func bindStateObservers() {
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncStatusItemVisibility()
                self?.syncStatusItemAppearance()
                self?.applyWindowAppearances()
            }
            .store(in: &cancellables)

        live.$connectedTrackpadCount
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncStatusItemAppearance()
            }
            .store(in: &cancellables)

        updater.$status
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncStatusItemAppearance()
            }
            .store(in: &cancellables)
    }

    private func applyWindowAppearances() {
        let appearance: NSAppearance?
        switch settings.appearanceMode {
        case .dark:
            appearance = NSAppearance(named: .darkAqua)
        case .light:
            appearance = NSAppearance(named: .aqua)
        case .system:
            appearance = nil
        }

        popover?.appearance = appearance
        controlWindow?.appearance = appearance
        settingsWindow?.appearance = appearance
        setupGuideWindow?.appearance = appearance
        accessibilityGuideWindow?.appearance = appearance

        let isDark: Bool
        switch settings.appearanceMode {
        case .dark: isDark = true
        case .light: isDark = false
        case .system:
            isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        let isWallpaper = settings.backdropStyle == .wallpaper
        if isWallpaper {
            controlWindow?.isOpaque = false
            controlWindow?.backgroundColor = .clear
            settingsWindow?.isOpaque = false
            settingsWindow?.backgroundColor = .clear
        } else {
            let bg = isDark
                ? NSColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
                : NSColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
            controlWindow?.isOpaque = true
            controlWindow?.backgroundColor = bg
            settingsWindow?.isOpaque = true
            settingsWindow?.backgroundColor = isDark ? NSColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1.0) : NSColor.windowBackgroundColor
        }
    }

    private func startLevelSyncTimerIfNeeded() {
        guard levelSyncTimer == nil else { return }
        levelSyncTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            guard let self else { return }
            let anyVisible = (self.popover?.isShown == true)
                || (self.controlWindow?.isVisible == true)
                || (self.settingsWindow?.isVisible == true)
            if anyVisible {
                self.refreshLevels()
                self.checkAccessibility(prompt: false)
            } else {
                self.stopLevelSyncTimer()
            }
        }
    }

    private func stopLevelSyncTimer() {
        levelSyncTimer?.invalidate()
        levelSyncTimer = nil
    }

    // MARK: - AppKit Menu Bar Icon, Popover & Context Menu

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let img: NSImage?
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
               let loaded = NSImage(contentsOf: url) {
                loaded.size = NSSize(width: 18, height: 18)
                loaded.isTemplate = true
                loaded.accessibilityDescription = "Motion Pad"
                img = loaded
            } else {
                let fallback = NSImage(systemSymbolName: "rectangle.inset.filled", accessibilityDescription: "Motion Pad")
                fallback?.isTemplate = true
                img = fallback
            }
            button.image = img
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        item.isVisible = settings.showMenuBarIcon && settings.didCompleteOnboarding
        statusItem = item
        syncStatusItemAppearance()

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        let hosting = NSHostingController(rootView: makePanelView(isWindow: false))
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = .preferredContentSize
        }
        pop.contentViewController = hosting
        popover = pop
    }

    private func syncStatusItemVisibility() {
        if statusItem == nil {
            setupStatusItem()
        }
        let shouldShow = settings.showMenuBarIcon && settings.didCompleteOnboarding
        statusItem?.isVisible = shouldShow
        if !shouldShow {
            popover?.performClose(nil)
            // Never strand the user without any visible UI when hiding the menu bar icon.
            if settings.didCompleteOnboarding {
                let hasVisibleMainWindow = (controlWindow?.isVisible == true) || (settingsWindow?.isVisible == true)
                if !hasVisibleMainWindow {
                    showControlWindow()
                }
            }
        }
    }

    private func syncStatusItemAppearance() {
        guard let button = statusItem?.button else { return }
        let noTrackpad = live.connectedTrackpadCount == 0
        button.appearsDisabled = !settings.isEnabled || noTrackpad

        if noTrackpad {
            button.toolTip = "Motion Pad — No Apple trackpad detected"
        } else if !settings.isEnabled {
            button.toolTip = "Motion Pad — Paused (Right-click to resume)"
        } else if case .available(let version, _, _, _, _) = updater.status, updater.dismissedVersion != version {
            button.toolTip = "Motion Pad — Update \(version) available"
        } else {
            button.toolTip = "Motion Pad — Active"
        }
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard settings.didCompleteOnboarding else {
            showSetupGuide()
            return
        }
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) == true)
        if isRightClick {
            popover?.performClose(nil)
            presentStatusContextMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func presentStatusContextMenu() {
        guard let item = statusItem, let button = item.button else { return }
        let menu = NSMenu()

        let statusTitle: String
        if live.connectedTrackpadCount == 0 {
            statusTitle = "Motion Pad — No Trackpad Detected"
        } else if settings.isEnabled {
            statusTitle = settings.isCustomPreset ? "Motion Pad — Active (Custom)" : "Motion Pad — Active (\(settings.selectedPreset.title))"
        } else {
            statusTitle = "Motion Pad — Paused"
        }
        let headerItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())

        let toggleItem = NSMenuItem(
            title: settings.isEnabled ? "Pause Motion Pad" : "Resume Motion Pad",
            action: #selector(toggleEnabledMenuAction(_:)),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        let presetParent = NSMenuItem(title: "Preset", action: nil, keyEquivalent: "")
        let presetMenu = NSMenu()
        for preset in EdgePreset.allCases {
            let pItem = NSMenuItem(title: preset.title, action: #selector(selectPresetMenuAction(_:)), keyEquivalent: "")
            pItem.target = self
            pItem.representedObject = preset.rawValue
            pItem.state = (!settings.isCustomPreset && settings.selectedPreset == preset) ? .on : .off
            presetMenu.addItem(pItem)
        }
        if settings.isCustomPreset {
            presetMenu.addItem(.separator())
            let customItem = NSMenuItem(title: "Custom", action: nil, keyEquivalent: "")
            customItem.state = .on
            customItem.isEnabled = false
            presetMenu.addItem(customItem)
        }
        presetParent.submenu = presetMenu
        menu.addItem(presetParent)

        menu.addItem(.separator())

        let controlItem = NSMenuItem(title: "Open Control Window", action: #selector(openControlWindowMenuAction(_:)), keyEquivalent: "")
        controlItem.target = self
        menu.addItem(controlItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsMenuAction(_:)), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let updateTitle: String
        if case .available(let version, _, _, _, _) = updater.status {
            updateTitle = "Update Available (\(version))…"
        } else {
            updateTitle = "Check for Updates…"
        }
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(checkUpdatesMenuAction(_:)), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Motion Pad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        item.menu = menu
        button.performClick(nil)
        item.menu = nil
    }

    private func openMenuBarPopover() {
        guard settings.didCompleteOnboarding else {
            showSetupGuide()
            return
        }
        if statusItem == nil {
            setupStatusItem()
        }
        if !settings.showMenuBarIcon {
            showControlWindow()
            return
        }
        statusItem?.isVisible = true
        guard let pop = popover, let button = statusItem?.button else { return }
        if !pop.isShown {
            live.panelRoute = .main
            checkAccessibility(prompt: false)
            refreshLevels()
            applyWindowAppearances()
            if let vc = pop.contentViewController {
                vc.view.layoutSubtreeIfNeeded()
                let fit = vc.view.fittingSize
                if fit.width >= 300 && fit.height >= 350 {
                    pop.contentSize = fit
                }
            }
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            clampPopoverToScreen()
            startLevelSyncTimerIfNeeded()
            DispatchQueue.main.async { [weak self] in
                self?.clampPopoverToScreen()
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard settings.didCompleteOnboarding else {
            showSetupGuide()
            return
        }
        guard let pop = popover, statusItem?.button != nil else { return }
        if pop.isShown {
            pop.performClose(sender)
        } else {
            openMenuBarPopover()
        }
    }

    private func clampPopoverToScreen() {
        guard let popWindow = popover?.contentViewController?.view.window,
              let screen = statusItem?.button?.window?.screen ?? popWindow.screen ?? NSScreen.main else {
            return
        }
        let visible = screen.visibleFrame
        var frame = popWindow.frame
        let maxHeight = visible.height - 16
        if frame.height > maxHeight {
            frame.size.height = maxHeight
        }
        if frame.maxY > visible.maxY {
            frame.origin.y = visible.maxY - frame.height
        }
        if frame.minY < visible.minY {
            frame.origin.y = visible.minY
        }
        if frame.maxX > visible.maxX {
            frame.origin.x = visible.maxX - frame.width
        }
        if frame.minX < visible.minX {
            frame.origin.x = visible.minX
        }
        if frame != popWindow.frame {
            popWindow.setFrame(frame, display: true, animate: false)
        }
    }

    private func clampWindowToScreen(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        var frame = window.frame
        if frame.height > visible.height - 24 {
            frame.size.height = visible.height - 24
        }
        if frame.width > visible.width - 24 {
            frame.size.width = visible.width - 24
        }
        if frame.maxY > visible.maxY {
            frame.origin.y = visible.maxY - frame.height
        }
        if frame.minY < visible.minY {
            frame.origin.y = visible.minY
        }
        if frame != window.frame {
            window.setFrame(frame, display: true, animate: false)
        }
    }

    // MARK: - Windows: Control Window & Dedicated Resizable Settings Window

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === setupGuideWindow {
            live.trackGuideFingers = false
            live.guideFingerActive = false
            if !settings.didCompleteOnboarding {
                NSApp.terminate(nil)
                return true
            }
        }
        if sender === accessibilityGuideWindow && !settings.didCompleteOnboarding {
            // Accessibility is optional — closing the guide enters the app cleanly instead of quitting.
            completeOnboardingAndOpenInMenuBar()
            return false
        }
        // Hide window instead of quitting so Motion Pad keeps running in background
        sender.orderOut(nil)
        return false
    }

    func showControlWindow() {
        guard settings.didCompleteOnboarding else {
            showSetupGuide()
            return
        }
        popover?.performClose(nil)
        checkAccessibility(prompt: false)
        refreshLevels()
        startLevelSyncTimerIfNeeded()

        if let window = controlWindow {
            window.level = .normal
            window.deminiaturize(nil)
            applyWindowAppearances()
            clampWindowToScreen(window)
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 356, height: 530),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Motion Pad"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.level = .normal
        window.isOpaque = true
        window.hasShadow = true
        window.isMovable = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        let hosting = NSHostingController(rootView: makePanelView(isWindow: true))
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = .preferredContentSize
        }
        window.contentViewController = hosting
        hosting.view.layoutSubtreeIfNeeded()
        let fit = hosting.view.fittingSize
        if fit.width >= 300 && fit.height >= 400 {
            window.setContentSize(fit)
        } else {
            window.setContentSize(NSSize(width: 348, height: 520))
        }
        window.minSize = NSSize(width: 348, height: 420)
        window.layoutIfNeeded()
        window.center()
        controlWindow = window
        applyWindowAppearances()
        clampWindowToScreen(window)

        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettingsWindow(tab: SettingsTab? = nil, focusCorner: TrackpadCorner? = nil) {
        guard settings.didCompleteOnboarding else {
            showSetupGuide()
            return
        }
        popover?.performClose(nil)
        checkAccessibility(prompt: false)
        refreshLevels()
        startLevelSyncTimerIfNeeded()

        if let tab {
            live.settingsTab = tab
        }
        live.focusedCorner = focusCorner

        if let window = settingsWindow {
            window.level = .normal
            window.deminiaturize(nil)
            applyWindowAppearances()
            clampWindowToScreen(window)
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 650),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Motion Pad Settings"
        window.minSize = NSSize(width: 860, height: 590)
        window.maxSize = NSSize(width: 1280, height: 880)
        window.level = .normal
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        let root = SettingsWindowView(
            settings: settings,
            live: live,
            updater: updater,
            onRefreshPermissions: { [weak self] in self?.openAccessibilitySettings() },
            onOpenLoginSettings: { [weak self] in self?.setOpenAtLogin($0) },
            onShowAccessibilityGuide: { [weak self] in self?.showAccessibilityGuide(isInitialSetup: false) },
            onShowSetupGuide: { [weak self] in self?.showSetupGuide() },
            onRefreshTrackpads: { [weak self] in self?.refreshTrackpads() }
        )
        let hosting = NSHostingController(rootView: root)
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = []
        }
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 980, height: 650))
        window.center()
        settingsWindow = window
        applyWindowAppearances()
        clampWindowToScreen(window)

        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makePanelView(isWindow: Bool) -> some View {
        MenuBarPanelView(
            settings: settings,
            live: live,
            updater: updater,
            isWindow: isWindow,
            onRefreshPermissions: { [weak self] in self?.openAccessibilitySettings() },
            onRefreshLevels: { [weak self] in self?.refreshLevels() },
            onOpenLoginSettings: { [weak self] in self?.setOpenAtLogin($0) },
            onShowAccessibilityGuide: { [weak self] in self?.showAccessibilityGuide(isInitialSetup: false) },
            onShowSetupGuide: { [weak self] in self?.showSetupGuide() },
            onOpenSettingsWindow: { [weak self] tab, corner in
                self?.showSettingsWindow(tab: tab, focusCorner: corner)
            },
            onOpenControlWindow: { [weak self] in self?.showControlWindow() },
            onRefreshTrackpads: { [weak self] in self?.refreshTrackpads() }
        )
        .preferredColorScheme(settings.appearanceMode.colorScheme)
    }

    func showSetupGuide() {
        popover?.performClose(nil)
        let size = NSSize(width: 600, height: 536)
        let view = SetupGuideView(settings: settings, live: live, hud: hud) { [weak self] in
            guard let self else { return }
            self.live.trackGuideFingers = false
            self.live.guideFingerActive = false
            self.setupGuideWindow?.orderOut(nil)
            if !AXIsProcessTrusted() && !self.settings.didCompleteOnboarding {
                self.showAccessibilityGuide(isInitialSetup: true)
            } else {
                self.completeOnboardingAndOpenInMenuBar()
            }
        }
        .preferredColorScheme(settings.appearanceMode.colorScheme)

        let hosting = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = []
        }

        live.trackGuideFingers = true

        if let win = setupGuideWindow {
            win.delegate = self
            win.contentViewController = hosting
            win.setContentSize(size)
            applyWindowAppearances()
            win.orderFrontRegardless()
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Welcome to Motion Pad"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.minSize = size
        win.maxSize = size
        win.level = .normal
        win.contentViewController = hosting
        win.setContentSize(size)
        win.center()
        setupGuideWindow = win
        applyWindowAppearances()
        win.orderFrontRegardless()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func completeOnboardingAndOpenInMenuBar() {
        checkAccessibility(prompt: false)
        settings.didCompleteOnboarding = true
        settings.didSeePermissionIntro = true
        settings.lastSeenAccessibilityGuideBuild = AppSettings.currentBuildID
        syncStatusItemVisibility()
        accessibilityGuideWindow?.orderOut(nil)
        setupGuideWindow?.orderOut(nil)
        DispatchQueue.main.async { [weak self] in
            self?.openMenuBarPopover()
        }
    }

    func showAccessibilityGuide(isInitialSetup: Bool = false) {
        popover?.performClose(nil)
        let size = NSSize(width: 660, height: 560)
        let view = AccessibilityGuideView(
            isInitialSetup: isInitialSetup,
            onOpenSettings: { [weak self] in
                self?.openAccessibilitySettings()
            },
            onOpenApp: { [weak self] in
                guard let self else { return }
                if isInitialSetup || !self.settings.didCompleteOnboarding {
                    self.completeOnboardingAndOpenInMenuBar()
                } else {
                    self.checkAccessibility(prompt: false)
                    self.accessibilityGuideWindow?.orderOut(nil)
                    self.openMenuBarPopover()
                }
            }
        )
        .preferredColorScheme(settings.appearanceMode.colorScheme)

        let hosting = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = []
        }

        if let win = accessibilityGuideWindow {
            win.delegate = self
            win.level = .normal
            win.minSize = size
            win.maxSize = size
            win.contentViewController = hosting
            win.setContentSize(size)
            applyWindowAppearances()
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "\(AppSettings.accessibilityPaneTitle) Guide"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.minSize = size
        win.maxSize = size
        win.level = .normal
        win.contentViewController = hosting
        win.setContentSize(size)
        win.center()
        accessibilityGuideWindow = win
        applyWindowAppearances()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Permissions & Hardware

    func checkAccessibility(prompt: Bool) {
        let trusted: Bool
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            trusted = AXIsProcessTrustedWithOptions(options)
        } else {
            trusted = AXIsProcessTrusted()
        }
        DispatchQueue.main.async {
            self.live.accessibilityGranted = trusted
            if trusted {
                self.live.showPostUpdateAccessibilityBanner = false
            }
        }
    }

    func openAccessibilitySettings() {
        checkAccessibility(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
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

    func refreshTrackpads() {
        let count = bridge?.restart() ?? 0
        DispatchQueue.main.async {
            self.live.connectedTrackpadCount = count
        }
    }

    private func reconcileOpenAtLogin() {
        guard settings.openAtLogin else { return }
        if !LoginItemHelper.isEnabled {
            _ = LoginItemHelper.setEnabled(true)
        }
    }

    func setOpenAtLogin(_ enabled: Bool) {
        let ok = LoginItemHelper.setEnabled(enabled)
        if !ok {
            DispatchQueue.main.async {
                self.settings.openAtLogin = LoginItemHelper.isEnabled
                self.live.loginItemWarning = "macOS blocked login item registration. Enable Motion Pad in System Settings → General → Login Items."
            }
        } else {
            DispatchQueue.main.async {
                self.live.loginItemWarning = nil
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
