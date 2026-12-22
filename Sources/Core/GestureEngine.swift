import AppKit
import Foundation

public struct TouchSample {
    public let id: Int32
    public let x: Float
    public let y: Float
    public let state: MTTouchState
}

/// Core single-finger edge, media strip, and corner double-tap recognizer.
/// - Zero main-thread dispatches on idle/ignored frames (0% lag).
/// - Strict edge-start locking: only fresh `makeTouch` landings inside an edge zone can trigger.
/// - Direction-along-edge gating: dragging inward cancels the touch instead of triggering.
/// - Rate-limited crisp ticks (~52 ms cooldown) so fast slides feel like distinct picker-wheel detents.
public final class GestureEngine {
    private let settings: AppSettings
    private let cursorLocker: CursorLocker
    private let system: SystemController
    private let live: LiveState
    private let hud: EdgeHUDController

    // Active single-finger gesture state
    private var trackedID: Int32 = -1
    private var ignoredID: Int32 = -1
    private var activeEdge: TrackpadEdge?
    private var startX: Float = 0
    private var startY: Float = 0
    private var lastX: Float = 0
    private var lastY: Float = 0
    private var touchStartTime: TimeInterval = 0
    private var deltaAccumulator: Float = 0
    private var lastTickTime: TimeInterval = 0
    private var engagedSlide = false
    private var didSkipThisTouch = false
    private var didLockCursor = false
    private var didHitLimitThisTouch = false

    // Double-tap tracking (corners + bottom media middle)
    private var lastCornerTap: (corner: TrackpadCorner, time: TimeInterval)?
    private var lastMediaMiddleTapTime: TimeInterval = 0

    public static let cornerZone: Float = 0.14
    private static let doubleTapInterval: TimeInterval = 0.40
    private static let tapMoveTolerance: Float = 0.06
    private static let mediaSwipeThreshold: Float = 0.14
    private static let slideEngageThreshold: Float = 0.016
    private static let minTickInterval: TimeInterval = 0.032

    public init(
        settings: AppSettings,
        cursorLocker: CursorLocker,
        system: SystemController,
        live: LiveState,
        hud: EdgeHUDController
    ) {
        self.settings = settings
        self.cursorLocker = cursorLocker
        self.system = system
        self.live = live
        self.hud = hud
    }

    // MARK: - Pure Testable Helpers

    public static func classifyCorner(x: Float, y: Float, zone: Float = cornerZone) -> TrackpadCorner? {
        let inLeft = x <= zone
        let inRight = x >= 1.0 - zone
        let inBottom = y <= zone
        let inTop = y >= 1.0 - zone

        if inLeft && inTop { return .topLeft }
        if inRight && inTop { return .topRight }
        if inLeft && inBottom { return .bottomLeft }
        if inRight && inBottom { return .bottomRight }
        return nil
    }

    public static func classifyEdge(
        x: Float,
        y: Float,
        edgeWidth: Float,
        activeArea: ActiveArea,
        leftEnabled: Bool,
        rightEnabled: Bool,
        topEnabled: Bool,
        bottomEnabled: Bool
    ) -> TrackpadEdge? {
        let w = max(0.02, min(0.15, edgeWidth))
        if leftEnabled && x <= w && y <= activeArea.maxStartY {
            return .left
        }
        if rightEnabled && x >= 1.0 - w && y <= activeArea.maxStartY {
            return .right
        }
        if topEnabled && y >= 1.0 - w {
            return .top
        }
        if bottomEnabled && y <= w {
            return .bottom
        }
        return nil
    }

    public static func isMovingAlongEdge(_ edge: TrackpadEdge, dx: Float, dy: Float) -> Bool {
        let adx = abs(dx)
        let ady = abs(dy)
        switch edge {
        case .left, .right:
            return ady >= adx * 1.35
        case .top, .bottom:
            return adx >= ady * 1.35
        }
    }

    public static func stepMultiplier(
        preciseSliding: Bool,
        fineControlEnabled: Bool,
        shiftHeld: Bool,
        optionHeld: Bool
    ) -> Float {
        if preciseSliding { return 0.5 }
        if fineControlEnabled && shiftHeld && optionHeld { return 0.25 }
        return 1.0
    }

    public static func passesModifierGuard(_ guardMode: ModifierGuard, flags: NSEvent.ModifierFlags) -> Bool {
        switch guardMode {
        case .none: return true
        case .fn: return flags.contains(.function)
        case .option: return flags.contains(.option)
        case .fnOrOption: return flags.contains(.function) || flags.contains(.option)
        }
    }

    // MARK: - Live Multitouch Entry Point

    public func processFrame(touches: UnsafePointer<MTContact>?, count: Int32) {
        guard settings.isEnabled else {
            if trackedID != -1 { endCurrentTouch() }
            ignoredID = -1
            return
        }
        guard let touches, count > 0 else {
            if trackedID != -1 { endCurrentTouch() }
            ignoredID = -1
            return
        }

        // Count actively touching fingers on stack (zero heap allocation)
        var touchingCount: Int32 = 0
        var activeIndex: Int32 = -1
        for i in 0..<Int(count) {
            let st = MTTouchState(rawValue: touches[i].state) ?? .notTracking
            if st.isTouching {
                touchingCount += 1
                activeIndex = Int32(i)
            }
        }

        // Palm rejection: ignore multi-finger touches
        if touchingCount > 1 {
            if trackedID != -1 {
                endCurrentTouch()
            }
            ignoredID = -1
            return
        }

        // Finger lifted
        if touchingCount == 0 {
            ignoredID = -1
            if trackedID != -1 {
                handleTouchUp()
            }
            return
        }

        let c = touches[Int(activeIndex)]
        let id = c.identifier
        let state = MTTouchState(rawValue: c.state) ?? .notTracking

        // Ignore touches already disqualified (started outside edge or exceeded palm size)
        if id == ignoredID {
            return
        }

        // Palm size rejection (checked at touch-down and continuously)
        if settings.palmRejectionEnabled && c.size > Float(settings.palmSizeThreshold) {
            if trackedID != -1 { endCurrentTouch() }
            ignoredID = id
            return
        }

        let sample = TouchSample(
            id: id,
            x: c.normalized.position.x,
            y: c.normalized.position.y,
            state: state
        )

        if trackedID == -1 {
            // Only start a gesture on a FRESH touch-down inside an edge or corner zone.
            // Prevents fingers dragged in from the center of the trackpad from triggering.
            guard sample.state == .makeTouch else {
                ignoredID = id
                return
            }
            beginTouch(sample)
        } else if sample.id == trackedID {
            continueTouch(sample)
        } else {
            endCurrentTouch()
            if sample.state == .makeTouch {
                beginTouch(sample)
            } else {
                ignoredID = id
            }
        }
    }

    private func beginTouch(_ t: TouchSample) {
        let now = ProcessInfo.processInfo.systemUptime
        let edgeWidth = Float(settings.edgeWidthPercent / 100.0)

        let edge = Self.classifyEdge(
            x: t.x,
            y: t.y,
            edgeWidth: edgeWidth,
            activeArea: settings.activeArea,
            leftEnabled: settings.leftEnabled,
            rightEnabled: settings.rightEnabled,
            topEnabled: settings.topEnabled,
            bottomEnabled: settings.bottomEnabled
        )

        let corner = settings.cornersEnabled ? Self.classifyCorner(x: t.x, y: t.y) : nil
        guard edge != nil || corner != nil else {
            ignoredID = t.id
            return
        }

        trackedID = t.id
        activeEdge = edge
        startX = t.x
        startY = t.y
        lastX = t.x
        lastY = t.y
        touchStartTime = now
        deltaAccumulator = 0
        engagedSlide = false
        didSkipThisTouch = false
        didHitLimitThisTouch = false
    }

    private func continueTouch(_ t: TouchSample) {
        let dx = t.x - lastX
        let dy = t.y - lastY
        lastX = t.x
        lastY = t.y

        guard let edge = activeEdge else { return }

        let totalDX = t.x - startX
        let totalDY = t.y - startY

        if !engagedSlide {
            let movement = max(abs(totalDX), abs(totalDY))
            guard movement >= Self.slideEngageThreshold else { return }

            // Must move predominantly ALONG the edge, not inward toward the trackpad center
            guard Self.isMovingAlongEdge(edge, dx: totalDX, dy: totalDY) else {
                ignoredID = trackedID
                endCurrentTouch()
                return
            }

            let flags = NSEvent.modifierFlags
            guard Self.passesModifierGuard(settings.modifierGuard, flags: flags) else {
                ignoredID = trackedID
                endCurrentTouch()
                return
            }

            engagedSlide = true
            lastCornerTap = nil
            if settings.holdPointer {
                cursorLocker.lock(hideCursor: true)
                didLockCursor = true
            }
        }

        let flags = NSEvent.modifierFlags
        let precision = Self.stepMultiplier(
            preciseSliding: settings.preciseSliding,
            fineControlEnabled: settings.fineControlEnabled,
            shiftHeld: flags.contains(.shift),
            optionHeld: flags.contains(.option)
        )

        // Sensitivity directly controls drag distance required per step (0.5x = slow/wide, 4.0x = fast/responsive)
        let baseStep: Float = Float(0.11 / max(0.4, settings.sensitivity))

        switch edge {
        case .left:
            deltaAccumulator += dy
            processRateLimitedStep(deltaThreshold: baseStep) { up in
                let isVolume = settings.swapSides
                self.adjustControl(isVolume: isVolume, up: up, precision: precision, edge: .left)
            }

        case .right:
            deltaAccumulator += dy
            processRateLimitedStep(deltaThreshold: baseStep) { up in
                let isVolume = !settings.swapSides
                self.adjustControl(isVolume: isVolume, up: up, precision: precision, edge: .right)
            }

        case .top:
            if settings.swapTopBottom {
                handleMediaSlide(dx: dx, totalDX: totalDX, precision: precision, edge: .top)
            } else {
                deltaAccumulator += dx
                processRateLimitedStep(deltaThreshold: baseStep) { up in
                    self.adjustKeyLight(up: up, precision: precision, edge: .top)
                }
            }

        case .bottom:
            if settings.swapTopBottom {
                deltaAccumulator += dx
                processRateLimitedStep(deltaThreshold: baseStep) { up in
                    self.adjustKeyLight(up: up, precision: precision, edge: .bottom)
                }
            } else {
                handleMediaSlide(dx: dx, totalDX: totalDX, precision: precision, edge: .bottom)
            }
        }
    }

    private func handleTouchUp() {
        let now = ProcessInfo.processInfo.systemUptime
        let moved = max(abs(lastX - startX), abs(lastY - startY))
        let elapsed = now - touchStartTime

        if !engagedSlide && moved <= Self.tapMoveTolerance && elapsed < 0.30 {
            if settings.cornersEnabled, let corner = Self.classifyCorner(x: startX, y: startY) {
                if let prev = lastCornerTap, prev.corner == corner, now - prev.time <= Self.doubleTapInterval {
                    lastCornerTap = nil
                    let action = settings.action(for: corner)
                    if action != .doNothing {
                        system.executeCornerAction(action)
                        fireFeedbackTick()
                        if action == .mute {
                            let muted = system.readMuted()
                            let label = muted ? "Muted" : "Unmuted"
                            let symbol = muted ? "speaker.slash.fill" : "speaker.wave.2.fill"
                            DispatchQueue.main.async {
                                self.live.isMuted = muted
                                self.live.activeStatusText = label
                            }
                            hud.show(edge: .top, title: label, symbol: symbol, value: muted ? 0.0 : self.system.readVolume(), kind: .media)
                        } else {
                            notifyHUD(edge: nil, label: action.label, value: 1.0, symbol: action.symbolName)
                        }
                    }
                } else {
                    lastCornerTap = (corner, now)
                }
            } else if activeEdge == (settings.swapTopBottom ? .top : .bottom),
                      (settings.swapTopBottom ? settings.topEnabled : settings.bottomEnabled) {
                handleMediaStripTap(x: startX, now: now, edge: settings.swapTopBottom ? .top : .bottom)
            }
        }

        endCurrentTouch()
    }

    private func handleMediaSlide(dx: Float, totalDX: Float, precision: Float, edge: TrackpadEdge) {
        if settings.slideToSeek {
            guard abs(dx) > 0.0005 else { return }
            let rangeSeconds = max(20.0, min(1000.0, settings.seekSecondsPerSwipe))
            let deltaSeconds = Double(dx) * rangeSeconds * Double(precision)
            system.seekMedia(deltaSeconds: deltaSeconds)

            let now = ProcessInfo.processInfo.systemUptime
            if now - lastTickTime >= 0.08 {
                lastTickTime = now
                notifyHUD(edge: edge, label: dx > 0 ? "Seek »" : "« Seek", value: 0.5)
            }
        } else if !didSkipThisTouch {
            if abs(totalDX) >= Self.mediaSwipeThreshold {
                didSkipThisTouch = true
                let forward = totalDX > 0
                system.skipTrack(forward: forward)
                fireFeedbackTick()
                notifyHUD(edge: edge, label: forward ? "Next Track" : "Previous Track", value: forward ? 1.0 : 0.0)
            }
        }
    }

    private func handleMediaStripTap(x: Float, now: TimeInterval, edge: TrackpadEdge) {
        if x < 0.34 {
            system.skipTrack(forward: false)
            fireFeedbackTick()
            notifyHUD(edge: edge, label: "Previous Track", value: 0.0)
        } else if x > 0.66 {
            system.skipTrack(forward: true)
            fireFeedbackTick()
            notifyHUD(edge: edge, label: "Next Track", value: 1.0)
        } else {
            if settings.mediaDoubleTapMiddle {
                if now - lastMediaMiddleTapTime <= Self.doubleTapInterval {
                    lastMediaMiddleTapTime = 0
                    system.playPause()
                    fireFeedbackTick()
                    notifyHUD(edge: edge, label: "Play / Pause", value: 0.5)
                } else {
                    lastMediaMiddleTapTime = now
                }
            } else {
                system.playPause()
                fireFeedbackTick()
                notifyHUD(edge: edge, label: "Play / Pause", value: 0.5)
            }
        }
    }

    private func endCurrentTouch() {
        if settings.slideToSeek && engagedSlide && activeEdge == (settings.swapTopBottom ? .top : .bottom) {
            system.endSeek()
        }
        if didLockCursor {
            cursorLocker.unlock()
            didLockCursor = false
        }
        trackedID = -1
        activeEdge = nil
        engagedSlide = false
        didSkipThisTouch = false
        didHitLimitThisTouch = false
        deltaAccumulator = 0

        DispatchQueue.main.async {
            if self.live.activeEdge != nil || self.live.activeStatusText != "Slide an edge" {
                self.live.activeEdge = nil
                self.live.activeStatusText = "Slide an edge"
            }
        }
    }

    /// Fires at most one step per cooldown window so fast slides produce crisp, distinct ticks
    /// (like an iOS picker wheel) instead of overlapping pulses.
    private func processRateLimitedStep(deltaThreshold: Float, apply: (Bool) -> Void) {
        let t = max(0.008, deltaThreshold)
        guard abs(deltaAccumulator) >= t else { return }

        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTickTime >= Self.minTickInterval else {
            // Clamp excess delta so ticks don't queue up and burst after cooldown
            deltaAccumulator = max(-t, min(t, deltaAccumulator))
            return
        }

        let up = deltaAccumulator > 0
        deltaAccumulator = 0
        lastTickTime = now
        apply(up)
    }

    private func fireFeedbackTick() {
        system.performHaptic(settings.hapticStrength)
        if settings.tickSoundEnabled {
            system.playTickSound(strength: settings.hapticStrength)
        }
    }

    private func adjustControl(isVolume: Bool, up: Bool, precision: Float, edge: TrackpadEdge) {
        let wantsNative = settings.hudStyle == .native && live.accessibilityGranted
        let delta = (up ? 1.0 : -1.0) * (1.0 / 16.0) * Double(precision)

        if isVolume {
            let prev = system.readVolume()
            let newLevel = system.adjustVolume(by: delta, postMediaKey: wantsNative)
            let hitLimit = abs(newLevel - prev) < 0.001 && (newLevel <= 0.001 || newLevel >= 0.999)
            if hitLimit {
                if !didHitLimitThisTouch {
                    didHitLimitThisTouch = true
                    system.performLimitHaptic()
                }
            } else {
                didHitLimitThisTouch = false
                fireFeedbackTick()
            }
            let pct = Int(round(newLevel * 100))
            DispatchQueue.main.async {
                self.live.volumeLevel = newLevel
                self.live.isMuted = newLevel <= 0.001
                self.live.activeEdge = edge
                self.live.activeStatusText = "Volume \(pct)%"
            }
            if !wantsNative {
                hud.show(edge: edge, title: "Volume", symbol: newLevel <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill", value: newLevel, kind: .volume)
            }
        } else {
            let prev = system.readBrightness()
            let newLevel = system.adjustBrightness(by: delta, postMediaKey: wantsNative)
            let hitLimit = abs(newLevel - prev) < 0.001 && (newLevel <= 0.001 || newLevel >= 0.999)
            if hitLimit {
                if !didHitLimitThisTouch {
                    didHitLimitThisTouch = true
                    system.performLimitHaptic()
                }
            } else {
                didHitLimitThisTouch = false
                fireFeedbackTick()
            }
            let pct = Int(round(newLevel * 100))
            DispatchQueue.main.async {
                self.live.brightnessLevel = newLevel
                self.live.activeEdge = edge
                self.live.activeStatusText = "Brightness \(pct)%"
            }
            if !wantsNative {
                hud.show(edge: edge, title: "Brightness", symbol: "sun.max.fill", value: newLevel, kind: .brightness)
            }
        }
    }

    private func adjustKeyLight(up: Bool, precision: Float, edge: TrackpadEdge) {
        let wantsNative = settings.hudStyle == .native && live.accessibilityGranted
        let delta = (up ? 1.0 : -1.0) * (1.0 / 16.0) * Double(precision)
        let prev = system.readKeyLight() ?? live.keyLightLevel
        let newLevel = system.adjustKeyLight(by: delta, postMediaKey: wantsNative)
        let hitLimit = abs(newLevel - prev) < 0.001 && (newLevel <= 0.001 || newLevel >= 0.999)
        if hitLimit {
            if !didHitLimitThisTouch {
                didHitLimitThisTouch = true
                system.performLimitHaptic()
            }
        } else {
            didHitLimitThisTouch = false
            fireFeedbackTick()
        }
        let pct = Int(round(newLevel * 100))

        DispatchQueue.main.async {
            self.live.keyLightLevel = newLevel
            self.live.activeEdge = edge
            self.live.activeStatusText = "Key light \(pct)%"
        }
        if !wantsNative {
            hud.show(edge: edge, title: "Key light", symbol: "light.max", value: newLevel, kind: .keyLight)
        }
    }

    private func notifyHUD(edge: TrackpadEdge?, label: String, value: Double, symbol: String? = nil) {
        DispatchQueue.main.async {
            self.live.activeEdge = edge
            self.live.activeStatusText = label
        }
        guard settings.hudStyle == .liquidGlass else { return }
        hud.show(edge: edge ?? .bottom, title: label, symbol: symbol ?? (edge == .bottom ? "music.note" : "sparkles"), value: value, kind: .media)
    }
}
