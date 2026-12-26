import AppKit
import SwiftUI
@testable import MotionPad

#if canImport(XCTest)
import XCTest
#elseif canImport(Testing)
import Testing
#endif

/// Shared assertions exercised by both XCTest (Xcode/CI) and Swift Testing (Command Line Tools).
private enum MotionPadTestSuite {
    static func assertTrue(_ cond: Bool, _ msg: String = "") {
        precondition(cond, msg)
    }

    static func runEdgeAndCornerTests() throws {
        assertTrue(
            GestureEngine.classifyEdge(x: 0.05, y: 0.4, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == .left
        )
        assertTrue(
            GestureEngine.classifyEdge(x: 0.94, y: 0.4, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == .right
        )
        assertTrue(
            GestureEngine.classifyEdge(x: 0.94, y: 0.70, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == nil
        )
        assertTrue(
            GestureEngine.classifyEdge(x: 0.50, y: 0.95, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == .top
        )
        assertTrue(
            GestureEngine.classifyEdge(x: 0.50, y: 0.04, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == .bottom
        )
        assertTrue(
            GestureEngine.classifyEdge(x: 0.50, y: 0.50, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true) == nil
        )

        assertTrue(GestureEngine.classifyCorner(x: 0.05, y: 0.95) == .topLeft)
        assertTrue(GestureEngine.classifyCorner(x: 0.95, y: 0.95) == .topRight)
        assertTrue(GestureEngine.classifyCorner(x: 0.05, y: 0.05) == .bottomLeft)
        assertTrue(GestureEngine.classifyCorner(x: 0.95, y: 0.05) == .bottomRight)
        assertTrue(GestureEngine.classifyCorner(x: 0.50, y: 0.50) == nil)
        assertTrue(GestureEngine.classifyCorner(x: 0.16, y: 0.05) == nil)
        assertTrue(GestureEngine.classifyCorner(x: 0.84, y: 0.05) == nil)
    }

    static func runPrecisionAndGuardTests() {
        assertTrue(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: false, optionHeld: false) == 1.0)
        assertTrue(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: true, optionHeld: true) == 0.25)
        assertTrue(GestureEngine.stepMultiplier(preciseSliding: true, fineControlEnabled: false, shiftHeld: false, optionHeld: false) == 0.5)
        // Fine control (⇧⌥) stacks over Precise sliding to give quarter-step precision
        assertTrue(GestureEngine.stepMultiplier(preciseSliding: true, fineControlEnabled: true, shiftHeld: true, optionHeld: true) == 0.25)

        assertTrue(GestureEngine.passesModifierGuard(.none, flags: []))
        assertTrue(!GestureEngine.passesModifierGuard(.fn, flags: []))
        assertTrue(GestureEngine.passesModifierGuard(.fn, flags: [.function]))
        assertTrue(!GestureEngine.passesModifierGuard(.option, flags: [.command]))
        assertTrue(GestureEngine.passesModifierGuard(.option, flags: [.option]))
        assertTrue(GestureEngine.passesModifierGuard(.fnOrOption, flags: [.function]))
        assertTrue(GestureEngine.passesModifierGuard(.fnOrOption, flags: [.option]))
        assertTrue(!GestureEngine.passesModifierGuard(.fnOrOption, flags: [.shift]))
    }

    static func runStrictnessAndFormattingTests() {
        assertTrue(GestureEngine.evaluateSlideGate(edge: .top, dx: 0.004, dy: 0.004, strictness: .strict) == .pending)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .top, dx: 0.0564, dy: 0.0205, strictness: .strict) == .cancel)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .top, dx: 0.08, dy: 0.002, strictness: .strict) == .pending)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .top, dx: 0.105, dy: 0.005, strictness: .strict) == .engage)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .left, dx: 0.0222, dy: 0.0611, strictness: .balanced) == .engage)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .right, dx: 0.0373, dy: 0.0532, strictness: .balanced) == .cancel)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .bottom, dx: 0.0418, dy: 0.0498, strictness: .relaxed) == .engage)
        assertTrue(GestureEngine.evaluateSlideGate(edge: .bottom, dx: 0.0275, dy: 0.0589, strictness: .relaxed) == .cancel)

        assertTrue(GestureEngine.formatSeekOffset(12.5) == "+12.5s")
        assertTrue(GestureEngine.formatSeekOffset(-8.0) == "-8.0s")
        assertTrue(GestureEngine.formatSeekOffset(65.0) == "+1m 05s")
        assertTrue(GestureEngine.formatSeekOffset(-130.0) == "-2m 10s")
    }

    static func runShortcutAndURLTests() throws {
        assertTrue(CornerAction.allCases.count == 16)
        assertTrue(CornerAction.allCases.contains(.nextTrack))
        assertTrue(CornerAction.allCases.contains(.previousTrack))
        assertTrue(CornerAction.allCases.contains(.customShortcut))
        assertTrue(CornerAction.allCases.contains(.openApp))
        assertTrue(CornerAction.allCases.contains(.openURL))

        // URL normalization + strict validation
        assertTrue(AppSettings.normalizeURLString("github.com")?.absoluteString == "https://github.com")
        assertTrue(AppSettings.normalizeURLString("https://example.com/path")?.absoluteString == "https://example.com/path")
        assertTrue(AppSettings.normalizeURLString("shortcuts://run-shortcut?name=Test")?.absoluteString == "shortcuts://run-shortcut?name=Test")
        assertTrue(AppSettings.normalizeURLString("mailto:test@example.com")?.absoluteString == "mailto:test@example.com")
        assertTrue(AppSettings.normalizeURLString("   ") == nil)
        assertTrue(AppSettings.normalizeURLString("") == nil)
        assertTrue(!AppSettings.isValidURLInput("not a domain"))
        assertTrue(!AppSettings.isValidURLInput("https://"))
        assertTrue(AppSettings.isValidURLInput("claude.ai"))

        // Codable round-trip
        let original = CustomShortcut(keyCode: 21, modifiers: CGEventFlags.maskCommand.union(.maskShift).rawValue, displayString: "⇧⌘4")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(CustomShortcut.self, from: data)
        assertTrue(decoded == original)

        // 3-token helper compatibility
        let tokens = [
            ShortcutKeyToken.token(forID: "cmd"),
            ShortcutKeyToken.token(forID: "shift"),
            ShortcutKeyToken.token(forID: "4")
        ]
        let built = CustomShortcut.from(tokens: tokens)
        assertTrue(built?.keyCode == 21)
        assertTrue(built?.displayString == "⇧⌘4")
        assertTrue(built?.toTokenIDs() == ["shift", "cmd", "4"])

        // 1-keystroke 4-modifier shortcut support (⌃⌥⇧⌘4)
        let fourMod = CustomShortcut.from(keyCode: 21, modifierFlags: [.control, .option, .shift, .command], fallbackSymbol: "4")
        assertTrue(fourMod?.displayString == "⌃⌥⇧⌘4")
        assertTrue(fourMod?.toTokenIDs(maxSlots: 5) == ["ctrl", "opt", "shift", "cmd", "4"])

        // Newly added backslash & grave tokens
        assertTrue(ShortcutKeyToken.token(forID: "backslash").keyCode == 42)
        assertTrue(ShortcutKeyToken.token(forID: "grave").keyCode == 50)
    }

    static func runPresetUndoAndResetTests() {
        let s = AppSettings()
        let initial = s.captureSnapshot()
        defer { s.restoreSnapshot(initial) }

        s.applyPreset(.bingeWatcher, recordUndo: false)
        assertTrue(!s.isCustomPreset)
        assertTrue(s.swapTopBottom)
        assertTrue(s.slideToSeek)
        assertTrue(s.swipeStrictness == .balanced)
        assertTrue(s.action(for: .topLeft) == .previousTrack)
        assertTrue(s.action(for: .topRight) == .nextTrack)

        // User customizes a corner
        s.setAction(.openURL, for: .topLeft)
        s.setCustomURL("https://example.org", for: .topLeft)
        s.markCustomized()
        assertTrue(s.isCustomPreset)

        // Applying another preset records undo snapshot
        s.applyPreset(.study, recordUndo: true)
        assertTrue(!s.isCustomPreset)
        assertTrue(s.customURL(for: .topLeft) == "https://www.youtube.com")
        assertTrue(s.lastPresetUndo?.presetTitle == "Study")

        // Undoing restores exact custom URL and custom flag
        s.undoLastPresetChange()
        assertTrue(s.isCustomPreset)
        assertTrue(s.action(for: .topLeft) == .openURL)
        assertTrue(s.customURL(for: .topLeft) == "https://example.org")
        assertTrue(s.lastPresetUndo == nil)

        s.applyPreset(.ai, recordUndo: false)
        assertTrue(s.customURL(for: .topLeft) == "https://claude.ai")
        assertTrue(s.customURL(for: .topRight) == "https://chatgpt.com")

        s.applyPreset(.productive, recordUndo: false)
        assertTrue(s.swipeStrictness == .strict)
        assertTrue(s.action(for: .topLeft) == .openApp)
        assertTrue(s.action(for: .topRight) == .openApp)
    }

    static func runHUDAndUpdaterTests() {
        let frame = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let sliderSize = NSSize(width: 268, height: 60)
        let sliderOrigin = EdgeHUDController.topMiddleOrigin(for: sliderSize, in: frame, topPadding: 14)
        assertTrue(abs(sliderOrigin.x - 586) < 0.5)
        assertTrue(abs(sliderOrigin.y - 801) < 0.5)

        let squareSize = NSSize(width: 124, height: 124)
        let squareOrigin = EdgeHUDController.topMiddleOrigin(for: squareSize, in: frame, topPadding: 14)
        assertTrue(abs(squareOrigin.x - 658) < 0.5)
        assertTrue(abs(squareOrigin.y - 737) < 0.5)

        assertTrue(UpdateChecker.isNewer(remote: "v1.2.0", current: "1.1.9"))
        assertTrue(UpdateChecker.isNewer(remote: "2.0.0", current: "1.9.9"))
        assertTrue(!UpdateChecker.isNewer(remote: "v1.0.0", current: "1.0.0"))
        assertTrue(!UpdateChecker.isNewer(remote: "0.9.5", current: "1.0.0"))

        let valid = String(repeating: "a", count: 64)
        assertTrue(UpdateChecker.parseSHA256Digest("sha256:\(valid.uppercased())") == valid)
        assertTrue(UpdateChecker.parseSHA256Digest(valid) == valid)
        assertTrue(UpdateChecker.parseSHA256Digest("sha256:short") == nil)
        assertTrue(UpdateChecker.parseSHA256Digest("md5:\(valid)") == nil)
        assertTrue(UpdateChecker.parseSHA256Digest(nil) == nil)

        assertTrue(!UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/Volumes/Motion Pad/Motion Pad.app")))
        assertTrue(!UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/private/var/folders/xx/AppTranslocation/ABC/d/Motion Pad.app")))
        assertTrue(!UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/tmp/not-an-app")))

        let script = UpdateChecker.buildSwapScript(
            pid: 12345,
            targetApp: URL(fileURLWithPath: "/Applications/Motion Pad.app"),
            stagedApp: URL(fileURLWithPath: "/Applications/.Motion Pad.app.update-1"),
            backupApp: URL(fileURLWithPath: "/Applications/.Motion Pad.app.backup-1"),
            workDir: URL(fileURLWithPath: "/tmp/work dir"),
            scriptFile: URL(fileURLWithPath: "/tmp/swap.sh")
        )
        assertTrue(script.contains("PID=12345"))
        assertTrue(script.contains("'/Applications/Motion Pad.app'"))
        assertTrue(script.contains("mv \"$BACKUP\" \"$TARGET\""))
        assertTrue(script.contains("open \"$TARGET\""))
    }

    static func runTouchFrameAndViewLayoutTests() {
        let settings = AppSettings()
        let initial = settings.captureSnapshot()
        let prevEnabled = settings.isEnabled
        let prevPalmEnabled = settings.palmRejectionEnabled
        let prevPalmThreshold = settings.palmSizeThreshold
        defer {
            settings.isEnabled = prevEnabled
            settings.palmRejectionEnabled = prevPalmEnabled
            settings.palmSizeThreshold = prevPalmThreshold
            settings.restoreSnapshot(initial)
        }

        let live = LiveState()
        let locker = CursorLocker()
        let hud = EdgeHUDController()
        let engine = GestureEngine(settings: settings, cursorLocker: locker, system: .shared, live: live, hud: hud)

        func makeContact(id: Int32, x: Float, y: Float, state: MTTouchState, size: Float = 0.9) -> MTContact {
            MTContact(
                frame: 1,
                timestamp: 0,
                identifier: id,
                state: state.rawValue,
                foo3: 0,
                foo4: 0,
                normalized: MTVector(position: MTPoint(x: x, y: y), velocity: MTPoint(x: 0, y: 0)),
                size: size,
                zero1: 0,
                angle: 0,
                majorAxis: 0,
                minorAxis: 0,
                mm: MTVector(position: MTPoint(x: 0, y: 0), velocity: MTPoint(x: 0, y: 0)),
                zero2: 0,
                zero3: 0,
                unk2: 0
            )
        }

        // 1. Guide mode routes finger positions cleanly without triggering system actions
        settings.isEnabled = true
        live.trackGuideFingers = true
        var contacts = [makeContact(id: 7, x: 0.96, y: 0.55, state: .makeTouch)]
        contacts.withUnsafeBufferPointer { buf in
            engine.processFrame(touches: buf.baseAddress, count: Int32(buf.count))
        }
        // Reset guide tracking cleanly
        live.trackGuideFingers = false
        engine.processFrame(touches: nil, count: 0)

        // 2. Center touch -> dragged into edge must remain ignored (strict edge-start)
        contacts = [makeContact(id: 10, x: 0.50, y: 0.50, state: .makeTouch)]
        contacts.withUnsafeBufferPointer { buf in
            engine.processFrame(touches: buf.baseAddress, count: Int32(buf.count))
        }
        contacts = [makeContact(id: 10, x: 0.98, y: 0.60, state: .touching)]
        contacts.withUnsafeBufferPointer { buf in
            engine.processFrame(touches: buf.baseAddress, count: Int32(buf.count))
        }
        assertTrue(live.activeEdge == nil, "Touch starting in center must not trigger edge")

        // 3. Large palm contact exceeds palm threshold -> ignored
        settings.palmRejectionEnabled = true
        settings.palmSizeThreshold = 1.5
        contacts = [makeContact(id: 11, x: 0.98, y: 0.40, state: .makeTouch, size: 2.2)]
        contacts.withUnsafeBufferPointer { buf in
            engine.processFrame(touches: buf.baseAddress, count: Int32(buf.count))
        }
        assertTrue(live.activeEdge == nil, "Oversized palm contact must be ignored")

        // 4. Multi-finger frame (>1 touch) ends/ignores gesture
        contacts = [
            makeContact(id: 12, x: 0.98, y: 0.30, state: .makeTouch),
            makeContact(id: 13, x: 0.40, y: 0.40, state: .touching)
        ]
        contacts.withUnsafeBufferPointer { buf in
            engine.processFrame(touches: buf.baseAddress, count: Int32(buf.count))
        }
        assertTrue(live.activeEdge == nil)

        // 5. SwiftUI view sizing & layout verification across all tabs and guides
        let updater = UpdateChecker()
        let prevIntro = settings.didSeePermissionIntro
        defer { settings.didSeePermissionIntro = prevIntro }

        // Test all-banners-visible worst case (0 trackpads + permission intro) stays clamped <= maxH
        live.connectedTrackpadCount = 0
        settings.didSeePermissionIntro = false
        let panelVC = NSHostingController(
            rootView: MenuBarPanelView(
                settings: settings,
                live: live,
                updater: updater,
                isWindow: false,
                onRefreshPermissions: {},
                onRefreshLevels: {},
                onOpenLoginSettings: { _ in }
            )
        )
        panelVC.view.layoutSubtreeIfNeeded()
        let worstCaseSize = panelVC.view.fittingSize
        let expectedMaxH = max(460, min(680, (NSScreen.main?.visibleFrame.height ?? 800) - 32))
        assertTrue(worstCaseSize.width >= 340 && worstCaseSize.width <= 360, "Unexpected panel width: \(worstCaseSize.width)")
        assertTrue(worstCaseSize.height >= 400 && worstCaseSize.height <= expectedMaxH, "Unexpected worst-case panel height: \(worstCaseSize.height) > \(expectedMaxH)")

        // Test normal steady-state (trackpad connected, permission intro dismissed) hugs tightly with zero dead space
        live.connectedTrackpadCount = 1
        settings.didSeePermissionIntro = true
        let normalPanelVC = NSHostingController(
            rootView: MenuBarPanelView(
                settings: settings,
                live: live,
                updater: updater,
                isWindow: false,
                onRefreshPermissions: {},
                onRefreshLevels: {},
                onOpenLoginSettings: { _ in }
            )
        )
        normalPanelVC.view.layoutSubtreeIfNeeded()
        let normalSize = normalPanelVC.view.fittingSize
        assertTrue(normalSize.height >= 430 && normalSize.height <= 560, "Unexpected normal panel height: \(normalSize.height)")

        // Verify unified haptic tick cooldown matches across all edges (prevents weak dampened side ticks)
        assertTrue(GestureEngine.tickInterval >= 0.065 && GestureEngine.tickInterval <= 0.08, "Unexpected tickInterval: \(GestureEngine.tickInterval)")

        // Verify unified single-panel 6:4 SettingsWindowView layout at minimum bounds (840x560) and default (940x620)
        let settingsVC = NSHostingController(
            rootView: SettingsWindowView(
                settings: settings,
                live: live,
                updater: updater,
                onRefreshPermissions: {},
                onOpenLoginSettings: { _ in },
                onShowAccessibilityGuide: {},
                onShowSetupGuide: {},
                onRefreshTrackpads: {}
            )
        )
        settingsVC.view.frame = NSRect(x: 0, y: 0, width: 860, height: 590)
        settingsVC.view.layoutSubtreeIfNeeded()
        assertTrue(settingsVC.view.fittingSize.width >= 860)

        let guideVC = NSHostingController(rootView: SetupGuideView(settings: settings, live: live, hud: hud, onFinish: {}))
        guideVC.view.layoutSubtreeIfNeeded()
        assertTrue(guideVC.view.fittingSize.width == 600)

        let accVC = NSHostingController(rootView: AccessibilityGuideView(isInitialSetup: true, onOpenSettings: {}, onOpenApp: {}))
        accVC.view.layoutSubtreeIfNeeded()
        assertTrue(accVC.view.fittingSize.width == 660)

        // Verify dynamic accessibility pane title matches OS major version
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 {
            assertTrue(AppSettings.accessibilityPaneTitle == "Device Control and Data Access")
        } else {
            assertTrue(AppSettings.accessibilityPaneTitle == "Accessibility")
        }

        // Verify Light & Dark rendering on both compact and large hero InteractiveTrackpadMap
        for scheme in [ColorScheme.dark, ColorScheme.light] {
            let mapVC = NSHostingController(
                rootView: InteractiveTrackpadMap(settings: settings, live: live, showEdgeGlow: true, showPalmCircle: true, large: true)
                    .environment(\.colorScheme, scheme)
                    .frame(width: 500)
            )
            mapVC.view.layoutSubtreeIfNeeded()
            let mSize = mapVC.view.fittingSize
            assertTrue(abs(mSize.width - 500) < 1 && mSize.height > 280, "Unexpected large map size \(mSize) for \(scheme)")
        }

        // Verify Settings window hosting inside real NSWindow at default 980x650
        let testWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 650),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        testWindow.isReleasedWhenClosed = false
        let settingsHost = NSHostingController(
            rootView: SettingsWindowView(
                settings: settings,
                live: live,
                updater: updater,
                onRefreshPermissions: {},
                onOpenLoginSettings: { _ in },
                onShowAccessibilityGuide: {},
                onShowSetupGuide: {},
                onRefreshTrackpads: {}
            )
        )
        if #available(macOS 13.0, *) {
            settingsHost.sizingOptions = []
        }
        testWindow.contentViewController = settingsHost
        testWindow.setContentSize(NSSize(width: 980, height: 650))
        testWindow.layoutIfNeeded()
        assertTrue(testWindow.frame.size.width >= 980 && testWindow.frame.size.height >= 650, "Unexpected testWindow frame: \(testWindow.frame)")
        testWindow.orderOut(nil)

        // Verify Control window hosting with preferredContentSize does not collapse
        let ctrlWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 348, height: 500),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        ctrlWindow.isReleasedWhenClosed = false
        let ctrlHost = NSHostingController(
            rootView: MenuBarPanelView(
                settings: settings,
                live: live,
                updater: updater,
                isWindow: true,
                onRefreshPermissions: {},
                onRefreshLevels: {},
                onOpenLoginSettings: { _ in }
            )
        )
        if #available(macOS 13.0, *) {
            ctrlHost.sizingOptions = .preferredContentSize
        }
        ctrlWindow.contentViewController = ctrlHost
        ctrlHost.view.layoutSubtreeIfNeeded()
        let ctrlFit = ctrlHost.view.fittingSize
        ctrlWindow.setContentSize(ctrlFit)
        ctrlWindow.layoutIfNeeded()
        assertTrue(ctrlWindow.frame.size.width >= 340 && ctrlWindow.frame.size.height >= 430, "Unexpected ctrlWindow frame: \(ctrlWindow.frame)")
        ctrlWindow.orderOut(nil)
    }
}

#if canImport(XCTest)
final class GestureEngineTests: XCTestCase {
    func testClassifyEdgeAndCorners() throws { try MotionPadTestSuite.runEdgeAndCornerTests() }
    func testPrecisionAndGuard() { MotionPadTestSuite.runPrecisionAndGuardTests() }
    func testSwipeStrictnessAndFormatting() { MotionPadTestSuite.runStrictnessAndFormattingTests() }
    func testShortcutsAndURLs() throws { try MotionPadTestSuite.runShortcutAndURLTests() }
    func testPresetsUndoAndReset() { MotionPadTestSuite.runPresetUndoAndResetTests() }
    func testHUDAndUpdater() { MotionPadTestSuite.runHUDAndUpdaterTests() }
    @MainActor func testTouchFramesAndViewLayouts() { MotionPadTestSuite.runTouchFrameAndViewLayoutTests() }
}
#elseif canImport(Testing)
struct GestureEngineSwiftTests {
    @Test func edgeAndCornerClassification() throws { try MotionPadTestSuite.runEdgeAndCornerTests() }
    @Test func precisionAndModifierGuard() { MotionPadTestSuite.runPrecisionAndGuardTests() }
    @Test func swipeStrictnessAndFormatting() { MotionPadTestSuite.runStrictnessAndFormattingTests() }
    @Test func shortcutsAndURLValidation() throws { try MotionPadTestSuite.runShortcutAndURLTests() }
    @Test func presetUndoAndCustomization() { MotionPadTestSuite.runPresetUndoAndResetTests() }
    @Test func hudOriginAndUpdater() { MotionPadTestSuite.runHUDAndUpdaterTests() }
    @Test @MainActor func touchFramesAndViewLayouts() { MotionPadTestSuite.runTouchFrameAndViewLayoutTests() }
}
#endif
