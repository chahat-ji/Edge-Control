import XCTest
@testable import EdgeControl

final class GestureEngineTests: XCTestCase {
    func testClassifyEdgeRespectsWidthAndActiveArea() {
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.05, y: 0.4, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .left
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.94, y: 0.4, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .right
        )
        XCTAssertNil(
            GestureEngine.classifyEdge(x: 0.94, y: 0.70, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true)
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.50, y: 0.95, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .top
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.50, y: 0.04, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .bottom
        )
        XCTAssertNil(
            GestureEngine.classifyEdge(x: 0.50, y: 0.50, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true)
        )
    }

    func testClassifyCorners() {
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.05, y: 0.95), .topLeft)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.95, y: 0.95), .topRight)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.05, y: 0.05), .bottomLeft)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.95, y: 0.05), .bottomRight)
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.50, y: 0.50))
        // Tighter cornerZone (0.14) keeps outer bottom strip taps clear for Previous/Next track
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.16, y: 0.05))
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.84, y: 0.05))
    }

    func testStepMultiplierQuarterSteps() {
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: false, optionHeld: false), 1.0)
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: true, optionHeld: true), 0.25)
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: true, fineControlEnabled: false, shiftHeld: false, optionHeld: false), 0.25)
    }

    func testSixteenCornerActionsPresent() {
        XCTAssertEqual(CornerAction.allCases.count, 16)
        XCTAssertTrue(CornerAction.allCases.contains(.nextTrack))
        XCTAssertTrue(CornerAction.allCases.contains(.previousTrack))
        XCTAssertTrue(CornerAction.allCases.contains(.customShortcut))
        XCTAssertTrue(CornerAction.allCases.contains(.openApp))
        XCTAssertTrue(CornerAction.allCases.contains(.openURL))
    }

    func testSwipeStrictnessGateAndDeadzone() {
        // Noise deadzone (< 0.8%): stays pending even at 45 degrees
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .top, dx: 0.004, dy: 0.004, strictness: .strict),
            .pending
        )
        // Strict (0–10°, 10%): leaving cone at 6% cancels immediately
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .top, dx: 0.0564, dy: 0.0205, strictness: .strict), // ~20° at 6%
            .cancel
        )
        // Strict: straight 8% still pending
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .top, dx: 0.08, dy: 0.002, strictness: .strict),
            .pending
        )
        // Strict: straight 10.5% engages
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .top, dx: 0.105, dy: 0.005, strictness: .strict),
            .engage
        )
        // Balanced (0–30°, 6%): 20° at 6.5% engages, 35° at 6.5% cancels
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .left, dx: 0.0222, dy: 0.0611, strictness: .balanced),
            .engage
        )
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .right, dx: 0.0373, dy: 0.0532, strictness: .balanced),
            .cancel
        )
        // Relaxed (0–60°, 6%): 50° at 6.5% engages, 65° at 6.5% cancels
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .bottom, dx: 0.0418, dy: 0.0498, strictness: .relaxed),
            .engage
        )
        XCTAssertEqual(
            GestureEngine.evaluateSlideGate(edge: .bottom, dx: 0.0275, dy: 0.0589, strictness: .relaxed),
            .cancel
        )
    }

    func testPresetsApplyExpectedDefaults() {
        let s = AppSettings()
        s.applyPreset(.bingeWatcher)
        XCTAssertTrue(s.swapTopBottom)
        XCTAssertTrue(s.slideToSeek)
        XCTAssertEqual(s.swipeStrictness, .balanced)
        XCTAssertEqual(s.action(for: .topLeft), .previousTrack)
        XCTAssertEqual(s.action(for: .topRight), .nextTrack)

        s.applyPreset(.study)
        XCTAssertEqual(s.action(for: .topLeft), .openURL)
        XCTAssertEqual(s.customURL(for: .topLeft), "https://www.youtube.com")

        s.applyPreset(.ai)
        XCTAssertEqual(s.customURL(for: .topLeft), "https://claude.ai")
        XCTAssertEqual(s.customURL(for: .topRight), "https://chatgpt.com")

        s.applyPreset(.productive)
        XCTAssertEqual(s.swipeStrictness, .strict)
        XCTAssertEqual(s.action(for: .topLeft), .openApp)
        XCTAssertEqual(s.action(for: .topRight), .openApp)
    }

    func testTopMiddleHUDOriginCentersHorizontally() {
        let frame = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let sliderSize = NSSize(width: 268, height: 60)
        let sliderOrigin = EdgeHUDController.topMiddleOrigin(for: sliderSize, in: frame, topPadding: 14)
        XCTAssertEqual(sliderOrigin.x, 586, accuracy: 0.5)
        XCTAssertEqual(sliderOrigin.y, 801, accuracy: 0.5)

        let squareSize = NSSize(width: 124, height: 124)
        let squareOrigin = EdgeHUDController.topMiddleOrigin(for: squareSize, in: frame, topPadding: 14)
        XCTAssertEqual(squareOrigin.x, 658, accuracy: 0.5)
        XCTAssertEqual(squareOrigin.y, 737, accuracy: 0.5)
    }

    func testNormalizeURLString() {
        XCTAssertEqual(AppSettings.normalizeURLString("github.com")?.absoluteString, "https://github.com")
        XCTAssertEqual(AppSettings.normalizeURLString("https://example.com/path")?.absoluteString, "https://example.com/path")
        XCTAssertEqual(AppSettings.normalizeURLString("shortcuts://run-shortcut?name=Test")?.absoluteString, "shortcuts://run-shortcut?name=Test")
        XCTAssertEqual(AppSettings.normalizeURLString("mailto:test@example.com")?.absoluteString, "mailto:test@example.com")
        XCTAssertNil(AppSettings.normalizeURLString("   "))
        XCTAssertNil(AppSettings.normalizeURLString(""))
    }

    func testCustomShortcutCodableRoundTrip() throws {
        let original = CustomShortcut(keyCode: 21, modifiers: CGEventFlags.maskCommand.union(.maskShift).rawValue, displayString: "⇧⌘4")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(CustomShortcut.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testShortcutFromThreeTokens() {
        let tokens = [
            ShortcutKeyToken.token(forID: "cmd"),
            ShortcutKeyToken.token(forID: "shift"),
            ShortcutKeyToken.token(forID: "4")
        ]
        let built = CustomShortcut.from(tokens: tokens)
        XCTAssertEqual(built?.keyCode, 21)
        XCTAssertEqual(built?.displayString, "⇧⌘4")
        XCTAssertEqual(built?.toTokenIDs(), ["shift", "cmd", "4"])
    }

    func testFormatSeekOffset() {
        XCTAssertEqual(GestureEngine.formatSeekOffset(12.5), "+12.5s")
        XCTAssertEqual(GestureEngine.formatSeekOffset(-8.0), "-8.0s")
        XCTAssertEqual(GestureEngine.formatSeekOffset(65.0), "+1m 05s")
        XCTAssertEqual(GestureEngine.formatSeekOffset(-130.0), "-2m 10s")
    }

    func testUpdateVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer(remote: "v1.2.0", current: "1.1.9"))
        XCTAssertTrue(UpdateChecker.isNewer(remote: "2.0.0", current: "1.9.9"))
        XCTAssertFalse(UpdateChecker.isNewer(remote: "v1.0.0", current: "1.0.0"))
        XCTAssertFalse(UpdateChecker.isNewer(remote: "0.9.5", current: "1.0.0"))
    }

    func testParseSHA256Digest() {
        let valid = String(repeating: "a", count: 64)
        XCTAssertEqual(UpdateChecker.parseSHA256Digest("sha256:\(valid.uppercased())"), valid)
        XCTAssertEqual(UpdateChecker.parseSHA256Digest(valid), valid)
        XCTAssertNil(UpdateChecker.parseSHA256Digest("sha256:short"))
        XCTAssertNil(UpdateChecker.parseSHA256Digest("md5:\(valid)"))
        XCTAssertNil(UpdateChecker.parseSHA256Digest(nil))
    }

    func testCanReplaceInPlaceRejectsReadOnlyLocations() {
        XCTAssertFalse(UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/Volumes/Edge Control/Edge Control.app")))
        XCTAssertFalse(UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/private/var/folders/xx/AppTranslocation/ABC/d/Edge Control.app")))
        XCTAssertFalse(UpdateChecker.canReplaceInPlace(appURL: URL(fileURLWithPath: "/tmp/not-an-app")))
    }

    func testSwapScriptQuotesPathsAndIncludesRollback() {
        let script = UpdateChecker.buildSwapScript(
            pid: 12345,
            targetApp: URL(fileURLWithPath: "/Applications/Edge Control.app"),
            stagedApp: URL(fileURLWithPath: "/Applications/.Edge Control.app.update-1"),
            backupApp: URL(fileURLWithPath: "/Applications/.Edge Control.app.backup-1"),
            workDir: URL(fileURLWithPath: "/tmp/work dir"),
            scriptFile: URL(fileURLWithPath: "/tmp/swap.sh")
        )
        XCTAssertTrue(script.contains("PID=12345"))
        XCTAssertTrue(script.contains("'/Applications/Edge Control.app'"))
        XCTAssertTrue(script.contains("mv \"$BACKUP\" \"$TARGET\""))
        XCTAssertTrue(script.contains("open \"$TARGET\""))
    }
}
