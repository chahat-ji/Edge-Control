import AppKit
import Foundation

public struct TouchSample {
    public let id: Int32
    public let x: Float
    public let y: Float
    public let state: MTTouchState
}

/// Core single-finger edge, media strip, and corner double-tap recognizer.
/// Hot path uses plain value types and avoids heap allocations on ignored frames.
public final class GestureEngine {
    private let settings: AppSettings
    private let cursorLocker: CursorLocker
    private let system: SystemController
    private let live: LiveState
    private let hud: EdgeHUDController

    // Active single-finger gesture state
    private var trackedID: Int32 = -1
    private var activeEdge: TrackpadEdge?
    private var startX: Float = 0
    private var startY: Float = 0
    private var lastX: Float = 0
    private var lastY: Float = 0
    private var touchStartTime: TimeInterval = 0
    private var deltaAccumulator: Float = 0
    private var engagedSlide = false
    private var didSkipThisTouch = false
    private var didLockCursor = false

    // Double-tap tracking (corners + bottom media middle)
    private var lastCornerTap: (corner: TrackpadCorner, time: TimeInterval)?
    private var lastMediaMiddleTapTime: TimeInterval = 0

    public static let cornerZone: Float = 0.18
    private static let doubleTapInterval: TimeInterval = 0.34
    private static let tapMoveTolerance: Float = 0.06
    private static let mediaSwipeThreshold: Float = 0.14
    private static let slideEngageThreshold: Float = 0.018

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
        let w = max(0.05, min(0.15, edgeWidth))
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

    public static func stepMultiplier(
        preciseSliding: Bool,
        fineControlEnabled: Bool,
        shiftHeld: Bool,
        optionHeld: Bool
    ) -> Float {
        if preciseSliding { return 0.25 }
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
            return
        }
        guard let touches, count > 0 else {
            if trackedID != -1 { endCurrentTouch() }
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
            if live.previewActive {
                DispatchQueue.main.async {
                    self.live.touchX = nil
                    self.live.touchY = nil
                }
            }
            return
        }

        // Finger lifted
        if touchingCount == 0 {
            if live.previewActive && (live.touchX != nil || live.touchY != nil) {
                DispatchQueue.main.async {
                    self.live.touchX = nil
                    self.live.touchY = nil
                }
            }
            if trackedID != -1 {
                handleTouchUp()
            }
            return
        }

        let c = touches[Int(activeIndex)]

        // Update live trackpad preview pointer only while preview is open
        if live.previewActive {
            let px = Double(max(0, min(1, c.normalized.position.x)))
            let py = Double(max(0, min(1, c.normalized.position.y)))
            DispatchQueue.main.async {
                self.live.touchX = px
                self.live.touchY = py
            }
        }

        // Single-touch palm size rejection
        if settings.palmRejectionEnabled && c.size > Float(settings.palmSizeThreshold) {
            if trackedID != -1 { endCurrentTouch() }
            return
        }
        let sample = TouchSample(
            id: c.identifier,
            x: c.normalized.position.x,
            y: c.normalized.position.y,
            state: MTTouchState(rawValue: c.state) ?? .notTracking
        )

        if trackedID == -1 {
            beginTouch(sample)
        } else if sample.id == trackedID {
            continueTouch(sample)
        } else {
            endCurrentTouch()
            beginTouch(sample)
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
        guard edge != nil || corner != nil else { return }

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
    }

    private func continueTouch(_ t: TouchSample) {
        let dx = t.x - lastX
        let dy = t.y - lastY
        lastX = t.x
        lastY = t.y

        guard let edge = activeEdge else { return }

        let totalDX = abs(t.x - startX)
        let totalDY = abs(t.y - startY)

        if !engagedSlide {
            let movement = (edge == .left || edge == .right) ? totalDY : totalDX
            guard movement >= Self.slideEngageThreshold else { return }

            let flags = NSEvent.modifierFlags
            guard Self.passesModifierGuard(settings.modifierGuard, flags: flags) else { return }

            engagedSlide = true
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

        // Base step threshold scaled by sensitivity (higher sensitivity = smaller drag needed)
        let baseStep: Float = Float(0.08 / max(0.5, settings.sensitivity))

        switch edge {
        case .left:
            deltaAccumulator += dy
            processSlideSteps(deltaThreshold: baseStep * precision) { up in
                let isVolume = settings.swapSides
                self.adjustControl(isVolume: isVolume, up: up, precision: precision, edge: .left)
            }

        case .right:
            deltaAccumulator += dy
            processSlideSteps(deltaThreshold: baseStep * precision) { up in
                let isVolume = !settings.swapSides
                self.adjustControl(isVolume: isVolume, up: up, precision: precision, edge: .right)
            }

        case .top:
            deltaAccumulator += dx
            processSlideSteps(deltaThreshold: baseStep * precision) { up in
                self.adjustKeyLight(up: up, precision: precision)
            }

        case .bottom:
            if settings.slideToSeek {
                deltaAccumulator += dx
                processSlideSteps(deltaThreshold: baseStep * 1.1) { forward in
                    self.system.seekMedia(forward: forward)
                    self.system.performHaptic(self.settings.hapticStrength)
                    self.notifyHUD(edge: .bottom, label: forward ? "Seek +" : "Seek −", value: 0.5)
                }
            } else if !didSkipThisTouch {
                let netX = t.x - startX
                if abs(netX) >= Self.mediaSwipeThreshold {
                    didSkipThisTouch = true
                    let forward = netX > 0
                    system.skipTrack(forward: forward)
                    system.performHaptic(settings.hapticStrength)
                    notifyHUD(edge: .bottom, label: forward ? "Next Track" : "Previous Track", value: forward ? 1.0 : 0.0)
                }
            }
        }
    }

    private func handleTouchUp() {
        let now = ProcessInfo.processInfo.systemUptime
        let moved = max(abs(lastX - startX), abs(lastY - startY))
        let elapsed = now - touchStartTime

        // Tap detection (only if finger didn't slide)
        if !engagedSlide && moved <= Self.tapMoveTolerance && elapsed < 0.30 {
            if settings.cornersEnabled, let corner = Self.classifyCorner(x: startX, y: startY) {
                if let prev = lastCornerTap, prev.corner == corner, now - prev.time <= Self.doubleTapInterval {
                    lastCornerTap = nil
                    let action = settings.action(for: corner)
                    if action != .doNothing {
                        system.executeCornerAction(action)
                        system.performHaptic(settings.hapticStrength)
                        notifyHUD(edge: nil, label: action.label, value: 1.0)
                    }
                } else {
                    lastCornerTap = (corner, now)
                }
            } else if activeEdge == .bottom && settings.bottomEnabled {
                handleMediaStripTap(x: startX, now: now)
            }
        }

        endCurrentTouch()
    }

    private func handleMediaStripTap(x: Float, now: TimeInterval) {
        if x < 0.34 {
            system.skipTrack(forward: false)
            system.performHaptic(settings.hapticStrength)
            notifyHUD(edge: .bottom, label: "Previous Track", value: 0.0)
        } else if x > 0.66 {
            system.skipTrack(forward: true)
            system.performHaptic(settings.hapticStrength)
            notifyHUD(edge: .bottom, label: "Next Track", value: 1.0)
        } else {
            if settings.mediaDoubleTapMiddle {
                if now - lastMediaMiddleTapTime <= Self.doubleTapInterval {
                    lastMediaMiddleTapTime = 0
                    system.playPause()
                    system.performHaptic(settings.hapticStrength)
                    notifyHUD(edge: .bottom, label: "Play / Pause", value: 0.5)
                } else {
                    lastMediaMiddleTapTime = now
                }
            } else {
                system.playPause()
                system.performHaptic(settings.hapticStrength)
                notifyHUD(edge: .bottom, label: "Play / Pause", value: 0.5)
            }
        }
    }

    private func endCurrentTouch() {
        if didLockCursor {
            cursorLocker.unlock()
            didLockCursor = false
        }
        trackedID = -1
        activeEdge = nil
        engagedSlide = false
        didSkipThisTouch = false
        deltaAccumulator = 0

        DispatchQueue.main.async {
            self.live.activeEdge = nil
            self.live.activeStatusText = "Slide an edge"
        }
    }

    private func processSlideSteps(deltaThreshold: Float, apply: (Bool) -> Void) {
        let t = max(0.004, deltaThreshold)
        while abs(deltaAccumulator) >= t {
            let up = deltaAccumulator > 0
            deltaAccumulator -= up ? t : -t
            apply(up)
        }
    }

    private func adjustControl(isVolume: Bool, up: Bool, precision: Float, edge: TrackpadEdge) {
        let useNative = settings.hudStyle == .native
        let delta = (up ? 1.0 : -1.0) * (1.0 / 16.0) * Double(precision)

        if isVolume {
            let newLevel = system.adjustVolume(by: delta, postMediaKey: useNative)
            system.performHaptic(settings.hapticStrength)
            DispatchQueue.main.async {
                self.live.volumeLevel = newLevel
                self.live.isMuted = newLevel <= 0.001
                self.live.activeEdge = edge
                self.live.activeStatusText = "Volume \(Int(round(newLevel * 100)))%"
            }
            if !useNative {
                hud.show(edge: edge, title: "Volume", symbol: newLevel <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill", value: newLevel, kind: .volume)
            }
        } else {
            let newLevel = system.adjustBrightness(by: delta, postMediaKey: useNative)
            system.performHaptic(settings.hapticStrength)
            DispatchQueue.main.async {
                self.live.brightnessLevel = newLevel
                self.live.activeEdge = edge
                self.live.activeStatusText = "Brightness \(Int(round(newLevel * 100)))%"
            }
            if !useNative {
                hud.show(edge: edge, title: "Brightness", symbol: "sun.max.fill", value: newLevel, kind: .brightness)
            }
        }
    }

    private func adjustKeyLight(up: Bool, precision: Float) {
        let useNative = settings.hudStyle == .native
        let delta = (up ? 1.0 : -1.0) * (1.0 / 16.0) * Double(precision)
        let newLevel = system.adjustKeyLight(by: delta, postMediaKey: useNative)
        system.performHaptic(settings.hapticStrength)

        DispatchQueue.main.async {
            self.live.keyLightLevel = newLevel
            self.live.activeEdge = .top
            self.live.activeStatusText = "Key light \(Int(round(newLevel * 100)))%"
        }
        if !useNative {
            hud.show(edge: .top, title: "Key light", symbol: "light.max", value: newLevel, kind: .keyLight)
        }
    }

    private func notifyHUD(edge: TrackpadEdge?, label: String, value: Double) {
        DispatchQueue.main.async {
            self.live.activeEdge = edge
            self.live.activeStatusText = label
        }
        guard settings.hudStyle == .liquidGlass else { return }
        hud.show(edge: edge ?? .bottom, title: label, symbol: edge == .bottom ? "music.note" : "sparkles", value: value, kind: .media)
    }
}
