import AppKit
import SwiftUI

private final class SetupGuideModel: ObservableObject {
    @Published var stepIndex: Int = 0 // 0=Vol, 1=Bri, 2=Seek, 3=Corner, 4=Width, 5=Sens, 6=Presets
    @Published var selectedPreset: EdgePreset
    @Published var interactedSteps: Set<Int> = []
    @Published var cornerActivated = false
    @Published var cornerTapHint = "Double-tap"
    @Published var lastCornerTap: TimeInterval = 0
    @Published var liveBarValue: CGFloat = 0.5
    @Published var pointerPos: CGPoint?
    @Published var lastHudTime: TimeInterval = 0
    @Published var lastFeedbackTime: TimeInterval = 0
    var lastFeedbackValue: Double?

    static let presetStep = 6
    static let totalSteps = 7

    init(initialPreset: EdgePreset) {
        self.selectedPreset = initialPreset
    }

    func select(_ index: Int) {
        let clamped = max(0, min(Self.presetStep, index))
        withAnimation(.easeInOut(duration: 0.2)) {
            stepIndex = clamped
            pointerPos = nil
            lastFeedbackTime = 0
            lastFeedbackValue = nil
            if clamped == 3 {
                cornerActivated = false
                cornerTapHint = "Double-tap"
                lastCornerTap = 0
            }
        }
    }

    func next() { select(stepIndex + 1) }
    func prev() { select(stepIndex - 1) }
    func skipToPresets() { select(Self.presetStep) }
}

/// Fixed-size onboarding wizard (600×528):
/// - Steps 0–2: calm dark-glass trackpad, single-direction light orb loop, real EdgeHUDController HUD on drag.
/// - Step 3: no edge lines, corner-pinned frosted-grey badges, double-tap activates top-right + real HUD.
/// - Steps 4–5: real working CapsuleSlider controls (Edge Width with blurred inner glow, Sensitivity), no animation.
/// - Step 6: segmented Preset tab strip with one full-size Home-style trackpad preview.
struct SetupGuideView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    let hud: EdgeHUDController
    @StateObject private var model: SetupGuideModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinish: () -> Void

    init(settings: AppSettings, live: LiveState, hud: EdgeHUDController, onFinish: @escaping () -> Void) {
        self.settings = settings
        self.live = live
        self.hud = hud
        self.onFinish = onFinish
        _model = StateObject(wrappedValue: SetupGuideModel(initialPreset: settings.selectedPreset))
    }

    private static let titles = [
        "Right Edge — Volume",
        "Left Edge — Brightness",
        "Top Edge — Media Seek",
        "Corner Double-Tap",
        "Edge Width",
        "Sensitivity"
    ]

    private static let descriptions = [
        "Glide up or down along the right edge. Try dragging it below to trigger the real HUD.",
        "Glide up or down along the left edge. Try dragging it below to trigger the real HUD.",
        "Glide left or right along the top edge. Try scrubbing it below to trigger the real HUD.",
        "Double-tap the top-right corner to trigger Next Track. Single taps only track touch.",
        "Adjust how wide the active glowing border is around each edge of your trackpad.",
        "Adjust how quickly a swipe changes volume, brightness, or keyboard backlight."
    ]

    private var headerIcon: String {
        switch model.stepIndex {
        case 4: return "arrow.left.and.right.to.line"
        case 5: return "waveform.path.ecg"
        case 6: return "square.grid.2x2.fill"
        default: return "hand.draw.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(MotionPadTheme.accent.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(MotionPadTheme.accent.opacity(0.38), lineWidth: 0.9)
                    )
                    .frame(width: 42, height: 42)
                    .overlay(
                        Image(systemName: headerIcon)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(MotionPadTheme.accent)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(model.stepIndex == SetupGuideModel.presetStep ? "Choose Your Preset" : "Motion Pad Guide")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                    Text(model.stepIndex == SetupGuideModel.presetStep
                         ? "Pick a layout — every edge, app, and URL can be customized later in Settings."
                         : "Step \(min(model.stepIndex + 1, 6)) of 6")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            // Fixed-height content stage
            ZStack {
                if model.stepIndex <= 2 {
                    gestureStage(step: model.stepIndex)
                        .id(model.stepIndex)
                        .transition(.opacity)
                } else if model.stepIndex == 3 {
                    cornerStage
                        .id(3)
                        .transition(.opacity)
                } else if model.stepIndex == 4 {
                    edgeWidthStage
                        .id(4)
                        .transition(.opacity)
                } else if model.stepIndex == 5 {
                    sensitivityStage
                        .id(5)
                        .transition(.opacity)
                } else {
                    presetTabStage
                        .id(SetupGuideModel.presetStep)
                        .transition(.opacity)
                }
            }
            .frame(width: 560, height: 326)
            .clipped()

            // Progress dots (keyboard & VoiceOver accessible)
            HStack(spacing: 6) {
                Spacer()
                ForEach(0..<SetupGuideModel.totalSteps, id: \.self) { i in
                    Button {
                        model.select(i)
                    } label: {
                        Capsule()
                            .fill(i == model.stepIndex ? MotionPadTheme.accent : (scheme == .dark ? Color.white.opacity(0.24) : Color.black.opacity(0.18)))
                            .frame(width: i == model.stepIndex ? 22 : 7, height: 7)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(i + 1) of \(SetupGuideModel.totalSteps)")
                    .accessibilityAddTraits(i == model.stepIndex ? .isSelected : [])
                }
                Spacer()
            }

            Divider().opacity(0.25)

            // Footer
            HStack {
                if model.stepIndex < SetupGuideModel.presetStep {
                    Button("Skip to Presets") { model.skipToPresets() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Button("Back") { model.prev() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .keyboardShortcut(.leftArrow, modifiers: [])
                }
                Spacer()
                if model.stepIndex > 0 && model.stepIndex < SetupGuideModel.presetStep {
                    Button("Back") { model.prev() }
                        .controlSize(.regular)
                        .keyboardShortcut(.leftArrow, modifiers: [])
                }
                if model.stepIndex < SetupGuideModel.presetStep {
                    Button(model.stepIndex == SetupGuideModel.presetStep - 1 ? "Choose Preset" : "Next") { model.next() }
                        .buttonStyle(.borderedProminent)
                        .tint(MotionPadTheme.accent)
                        .controlSize(.regular)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                } else {
                    Button("Apply & Start") {
                        settings.applyPreset(model.selectedPreset, recordUndo: false)
                        onFinish()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.selectedPreset.accentColor)
                    .controlSize(.regular)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 600, height: 536, alignment: .top)
        .background(scheme == .dark ? Color(red: 0.08, green: 0.09, blue: 0.12) : MotionPadTheme.lightCanvas)
    }

    // MARK: - Calm Dark-Glass Trackpad Surface

    private var trackpadSurface: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(
                RadialGradient(
                    colors: [Color.white.opacity(0.05), Color(red: 0.06, green: 0.07, blue: 0.09)],
                    center: .center,
                    startRadius: 20,
                    endRadius: 260
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1.0)
            )
    }

    // MARK: - Steps 0–2: Calm Single-Direction Orb + Live Real HUD Trigger

    private func gestureStage(step: Int) -> some View {
        let safeStep = max(0, min(Self.titles.count - 1, step))
        let isVolume = safeStep == 0
        let isBrightness = safeStep == 1
        let isSeek = safeStep == 2
        let accent: Color = isVolume ? MotionPadTheme.volumeTop : (isBrightness ? MotionPadTheme.brightnessTop : MotionPadTheme.accent)
        let interacted = model.interactedSteps.contains(safeStep)
        let padW: CGFloat = 440
        let padH: CGFloat = 240

        return VStack(spacing: 12) {
            ZStack {
                trackpadSurface
                    .frame(width: padW, height: padH)

                // Hairline rails
                Capsule().fill(isBrightness ? accent : Color.white.opacity(0.12))
                    .frame(width: 2.2, height: 176)
                    .shadow(color: isBrightness ? accent.opacity(0.85) : .clear, radius: 6)
                    .offset(x: -padW / 2 + 9)

                Capsule().fill(isVolume ? accent : Color.white.opacity(0.12))
                    .frame(width: 2.2, height: 176)
                    .shadow(color: isVolume ? accent.opacity(0.85) : .clear, radius: 6)
                    .offset(x: padW / 2 - 9)

                Capsule().fill(isSeek ? accent : Color.white.opacity(0.12))
                    .frame(width: 340, height: 2.2)
                    .shadow(color: isSeek ? accent.opacity(0.85) : .clear, radius: 6)
                    .offset(y: -padH / 2 + 9)

                Capsule().fill(Color.white.opacity(0.10))
                    .frame(width: 340, height: 2.0)
                    .offset(y: padH / 2 - 9)

                // Soft feathered radial edge wash matching the HTML preview (no hard edge!)
                if isVolume {
                    edgeWash(alignment: .trailing, color: accent, padW: padW, padH: padH)
                } else if isBrightness {
                    edgeWash(alignment: .leading, color: accent, padW: padW, padH: padH)
                } else {
                    edgeWash(alignment: .top, color: accent, padW: padW, padH: padH)
                }

                // Live filling edge bar ONLY after user interacts
                if interacted {
                    if isSeek {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Rectangle().fill(accent).frame(width: 340 * model.liveBarValue)
                        }
                        .frame(width: 340, height: 5)
                        .clipShape(Capsule())
                        .offset(y: -padH / 2 + 9)
                    } else {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Rectangle().fill(accent).frame(height: 176 * model.liveBarValue)
                        }
                        .frame(width: 5, height: 176)
                        .clipShape(Capsule())
                        .offset(x: isBrightness ? (-padW / 2 + 9) : (padW / 2 - 9))
                    }
                }

                // Single-direction ease orb until user drags (static indicator under Reduce Motion)
                if !interacted && !reduceMotion {
                    TimelineView(.animation) { timeline in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        let cycle = (t.truncatingRemainder(dividingBy: 2.1)) / 2.1
                        // Ease-in-out glide from 0 -> 1, fade in/out cleanly, reset at bottom/left
                        let eased = cycle < 0.78 ? CGFloat(0.5 - 0.5 * cos((cycle / 0.78) * .pi)) : 1.0
                        let alpha: Double = cycle < 0.14 ? cycle / 0.14 : (cycle > 0.76 ? max(0, (0.90 - cycle) / 0.14) : 1.0)
                        radialOrb(color: accent)
                            .opacity(alpha)
                            .offset(
                                x: isSeek ? (-135 + eased * 270) : (isBrightness ? (-padW / 2 + 24) : (padW / 2 - 24)),
                                y: isSeek ? (-padH / 2 + 22) : (78 - eased * 156)
                            )
                    }
                } else if !interacted && reduceMotion {
                    Image(systemName: isSeek ? "arrow.left.and.right" : "arrow.up.and.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                        .offset(
                            x: isSeek ? 0 : (isBrightness ? (-padW / 2 + 24) : (padW / 2 - 24)),
                            y: isSeek ? (-padH / 2 + 24) : 0
                        )
                }

                // Live user touch circle (real physical trackpad finger OR mouse drag)
                if live.guideFingerActive {
                    radialOrb(color: accent)
                        .position(
                            x: CGFloat(live.guideFingerX) * padW,
                            y: (1.0 - CGFloat(live.guideFingerY)) * padH
                        )
                } else if let pt = model.pointerPos {
                    radialOrb(color: accent)
                        .position(pt)
                }

                if !interacted {
                    Text(isSeek ? "Slide left & right along the top edge" : (isBrightness ? "Slide up & down on the left edge" : "Slide up & down on the right edge"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
            .frame(width: padW, height: padH)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onChange(of: live.guideFingerX) { fx in
                guard live.guideFingerActive, isSeek else { return }
                let fy = live.guideFingerY
                if fy >= 0.80 {
                    model.interactedSteps.insert(safeStep)
                    let val = Double(max(0, min(1, fx)))
                    model.liveBarValue = CGFloat(val)
                    triggerRealHUD(step: safeStep, value: val)
                }
            }
            .onChange(of: live.guideFingerY) { fy in
                guard live.guideFingerActive, !isSeek else { return }
                let fx = live.guideFingerX
                let onTargetEdge = isBrightness ? (fx <= 0.22) : (fx >= 0.78)
                if onTargetEdge {
                    model.interactedSteps.insert(safeStep)
                    let val = Double(max(0, min(1, fy)))
                    model.liveBarValue = CGFloat(val)
                    triggerRealHUD(step: safeStep, value: val)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let x = max(12, min(padW - 12, value.location.x))
                        let y = max(12, min(padH - 12, value.location.y))
                        model.pointerPos = CGPoint(
                            x: isSeek ? x : (isBrightness ? 24 : padW - 24),
                            y: isSeek ? 22 : y
                        )
                        model.interactedSteps.insert(safeStep)
                        let pct = isSeek ? (x / padW) : (1.0 - y / padH)
                        let clamped = max(0, min(1, pct))
                        model.liveBarValue = clamped
                        triggerRealHUD(step: safeStep, value: Double(clamped))
                    }
                    .onEnded { _ in
                        model.pointerPos = nil
                    }
            )

            captionBlock(title: Self.titles[safeStep], desc: Self.descriptions[safeStep])
        }
    }

    // Guide uses a calm, fixed relaxed feedback profile instead of the user's own settings.
    private static let guideHapticStrength: HapticStrength = .light
    private static let guideMinHudInterval: TimeInterval = 0.04
    private static let guideMinFeedbackInterval: TimeInterval = 0.16
    private static let guideMinFeedbackDelta: Double = Double(SwipeStrictness.relaxed.minTravel)

    private func triggerRealHUD(step: Int, value: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - model.lastHudTime >= Self.guideMinHudInterval else { return }
        model.lastHudTime = now

        let movedEnough: Bool
        if let lastVal = model.lastFeedbackValue {
            movedEnough = abs(value - lastVal) >= Self.guideMinFeedbackDelta
        } else {
            movedEnough = true
        }
        if movedEnough && now - model.lastFeedbackTime >= Self.guideMinFeedbackInterval {
            model.lastFeedbackTime = now
            model.lastFeedbackValue = value
            SystemController.shared.performHaptic(Self.guideHapticStrength)
            if settings.tickSoundEnabled {
                SystemController.shared.playTickSound(strength: Self.guideHapticStrength)
            }
        }

        switch step {
        case 0:
            hud.show(edge: .right, title: "Volume", symbol: "speaker.wave.2.fill", value: value, kind: .volume)
        case 1:
            hud.show(edge: .left, title: "Display", symbol: "sun.max.fill", value: value, kind: .brightness)
        case 2:
            let secs = Int(round(value * 120))
            let clock = String(format: "%d:%02d", secs / 60, secs % 60)
            hud.show(edge: .top, title: "Seek", symbol: "forward.fill", value: value, kind: .seek, actionText: clock, elapsedText: clock, durationText: "2:00")
        default:
            break
        }
    }

    private func edgeWash(alignment: Alignment, color: Color, padW: CGFloat, padH: CGFloat) -> some View {
        let center: UnitPoint
        let endRadius: CGFloat
        switch alignment {
        case .leading:
            center = UnitPoint(x: 0.0, y: 0.5)
            endRadius = 118
        case .trailing:
            center = UnitPoint(x: 1.0, y: 0.5)
            endRadius = 118
        default:
            center = UnitPoint(x: 0.5, y: 0.0)
            endRadius = 175
        }
        return RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(
                RadialGradient(
                    colors: [color.opacity(0.36), color.opacity(0.11), .clear],
                    center: center,
                    startRadius: 2,
                    endRadius: endRadius
                )
            )
            .frame(width: padW, height: padH)
            .allowsHitTesting(false)
    }

    private func radialOrb(color: Color) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [.white.opacity(0.92), color.opacity(0.55), color.opacity(0.10), .clear],
                    center: .center,
                    startRadius: 2,
                    endRadius: 22
                )
            )
            .frame(width: 44, height: 44)
    }

    // MARK: - Step 3: Corner Double-Tap (No Edge Lines, Real Corner Badges)

    private var cornerStage: some View {
        let padW: CGFloat = 440
        let padH: CGFloat = 240

        return VStack(spacing: 12) {
            ZStack {
                trackpadSurface
                    .frame(width: padW, height: padH)

                // Corner-pinned rounded-square grey badges matching app
                VStack {
                    HStack {
                        guideCornerBadge(icon: "backward.end.fill", label: "Prev", highlighted: false, labelFirst: false)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(model.cornerActivated ? "Activated" : model.cornerTapHint)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(model.cornerActivated ? MotionPadTheme.volumeTop : .white.opacity(0.9))
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(model.cornerActivated ? MotionPadTheme.volumeTop.opacity(0.30) : MotionPadTheme.accent.opacity(0.24))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(model.cornerActivated ? MotionPadTheme.volumeTop : MotionPadTheme.accent, lineWidth: 1.1)
                                )
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Image(systemName: "forward.end.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                )
                                .overlay(
                                    Group {
                                        if !model.cornerActivated && !reduceMotion {
                                            TimelineView(.animation) { timeline in
                                                let p = CGFloat((timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.5)) / 1.5)
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(MotionPadTheme.accent.opacity(Double(1.0 - p)), lineWidth: 1.6)
                                                    .frame(width: 28, height: 28)
                                                    .scaleEffect(1.0 + p * 0.55)
                                            }
                                            .allowsHitTesting(false)
                                        }
                                    }
                                )
                                .frame(width: 28, height: 28)
                        }
                    }
                    Spacer()
                    HStack {
                        guideCornerBadge(icon: "speaker.slash.fill", label: "Mute", highlighted: false, labelFirst: false)
                        Spacer()
                        guideCornerBadge(icon: "playpause.fill", label: "Play / Pause", highlighted: false, labelFirst: true)
                    }
                }
                .padding(12)
                .frame(width: padW, height: padH)

                if live.guideFingerActive {
                    radialOrb(color: MotionPadTheme.accent)
                        .position(
                            x: CGFloat(live.guideFingerX) * padW,
                            y: (1.0 - CGFloat(live.guideFingerY)) * padH
                        )
                } else if let pt = model.pointerPos {
                    radialOrb(color: MotionPadTheme.accent)
                        .position(pt)
                }

                Text(model.cornerActivated ? "Double-tap detected!" : "Touch anywhere to track · Double-tap top-right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.56))
            }
            .frame(width: padW, height: padH)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onChange(of: live.guideFingerActive) { active in
                guard active else { return }
                let inTR = GestureEngine.classifyCorner(x: live.guideFingerX, y: live.guideFingerY) == .topRight
                let now = ProcessInfo.processInfo.systemUptime
                if inTR && now - model.lastCornerTap <= 0.40 {
                    model.lastCornerTap = 0
                    model.cornerActivated = true
                    model.cornerTapHint = "Activated"
                    SystemController.shared.performHaptic(Self.guideHapticStrength)
                    if settings.tickSoundEnabled {
                        SystemController.shared.playTickSound(strength: Self.guideHapticStrength)
                    }
                    hud.show(edge: .top, title: "Next Track", symbol: "forward.fill", value: 1.0, kind: .media, actionText: "Next")
                } else {
                    model.lastCornerTap = inTR ? now : 0
                    if inTR { model.cornerTapHint = "Tap again!" }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        let loc = value.location
                        model.pointerPos = loc
                        let inTR = loc.x > padW - 96 && loc.y < 68
                        let now = ProcessInfo.processInfo.systemUptime
                        if inTR && now - model.lastCornerTap <= 0.45 {
                            model.lastCornerTap = 0
                            model.cornerActivated = true
                            model.cornerTapHint = "Activated"
                            SystemController.shared.performHaptic(Self.guideHapticStrength)
                            if settings.tickSoundEnabled {
                                SystemController.shared.playTickSound(strength: Self.guideHapticStrength)
                            }
                            hud.show(edge: .top, title: "Next Track", symbol: "forward.fill", value: 1.0, kind: .media, actionText: "Next")
                        } else {
                            model.lastCornerTap = inTR ? now : 0
                            if inTR { model.cornerTapHint = "Tap again!" }
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                            model.pointerPos = nil
                        }
                    }
            )

            captionBlock(title: Self.titles[3], desc: Self.descriptions[3])
        }
    }

    private func guideCornerBadge(icon: String, label: String, highlighted: Bool, labelFirst: Bool) -> some View {
        let iconView = RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.white.opacity(highlighted ? 0.22 : 0.13))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.white.opacity(highlighted ? 0.42 : 0.22), lineWidth: 0.75)
            )
            .frame(width: 28, height: 28)
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            )
        let textView = Text(label)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.58))
        return HStack(spacing: 6) {
            if labelFirst { textView; iconView } else { iconView; textView }
        }
    }

    // MARK: - Step 4: Edge Width (Blurred Glow + Real CapsuleSlider, No Animation)

    private var edgeWidthStage: some View {
        let edgeFrac = max(0.02, min(0.15, settings.edgeWidthPercent / 100.0))
        let glowStroke = CGFloat(6 + edgeFrac * 180)
        return VStack(spacing: 14) {
            ZStack {
                trackpadSurface
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(MotionPadTheme.accent.opacity(0.92), lineWidth: glowStroke)
                    .blur(radius: max(8, glowStroke * 0.48))
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.9)
                Text("Active edge zone: \(Int(round(settings.edgeWidthPercent)))%")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .frame(width: 440, height: 214)

            CapsuleSlider(
                icon: "arrow.left.and.right.to.line",
                title: "Edge width",
                valueText: "\(Int(round(settings.edgeWidthPercent)))%",
                value: $settings.edgeWidthPercent,
                range: 2...15
            )
            .frame(width: 440)

            Text(Self.descriptions[4])
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .lineLimit(2)
        }
    }

    // MARK: - Step 5: Sensitivity (Real CapsuleSlider, No Animation)

    private var sensitivityStage: some View {
        VStack(spacing: 14) {
            ZStack {
                trackpadSurface
                VStack(spacing: 8) {
                    Text(String(format: "%.1f×", settings.sensitivity))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(MotionPadTheme.accent)
                    Text(settings.sensitivity < 1.3
                         ? "Slower & finer — longer swipe for full range"
                         : (settings.sensitivity > 2.8
                            ? "Fast & responsive — shorter swipe reaches 100%"
                            : "Balanced swipe speed for everyday use"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(width: 440, height: 214)

            CapsuleSlider(
                icon: "waveform.path.ecg",
                title: "Sensitivity",
                valueText: String(format: "%.1f×", settings.sensitivity),
                value: $settings.sensitivity,
                range: 0.5...4.0
            )
            .frame(width: 440)

            Text(Self.descriptions[5])
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .lineLimit(2)
        }
    }

    // MARK: - Step 6: Tabbed Preset Picker (Full Home-Style Trackpad)

    private var presetTabStage: some View {
        let p = model.selectedPreset
        let topIsSeek = (p == .bingeWatcher || p == .study)
        return VStack(spacing: 14) {
            // Segmented tab strip
            HStack(spacing: 6) {
                ForEach(EdgePreset.allCases) { preset in
                    let on = preset == model.selectedPreset
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            model.selectedPreset = preset
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(on ? Color.white : preset.accentColor)
                                .frame(width: 6, height: 6)
                            Text(preset.title)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(on ? Color.white : (scheme == .dark ? Color.white.opacity(0.75) : Color.primary))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(on ? preset.accentColor : (scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Single full-size Home-style trackpad
            ZStack {
                trackpadSurface
                HStack(spacing: 12) {
                    // Left column: TL corner + Brightness slider + BL corner
                    VStack(spacing: 6) {
                        presetCorner(preset: p, isTop: true, isLeft: true)
                        staticVerticalBar(pct: 0.68, top: MotionPadTheme.brightnessTop, bottom: MotionPadTheme.brightnessBottom, icon: "sun.max.fill", label: "68")
                        presetCorner(preset: p, isTop: false, isLeft: true)
                    }
                    .frame(width: 52)

                    // Center column: Top pill + summary + Bottom pill
                    VStack(spacing: 0) {
                        presetEdgePill(isMedia: topIsSeek)
                        Spacer()
                        VStack(spacing: 4) {
                            Text(p.title)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(p.accentColor)
                            Text(p.subtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.68))
                        }
                        Spacer()
                        presetEdgePill(isMedia: !topIsSeek)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Right column: TR corner + Volume slider + BR corner
                    VStack(spacing: 6) {
                        presetCorner(preset: p, isTop: true, isLeft: false)
                        staticVerticalBar(pct: 0.54, top: MotionPadTheme.volumeTop, bottom: MotionPadTheme.volumeBottom, icon: "speaker.wave.2.fill", label: "54")
                        presetCorner(preset: p, isTop: false, isLeft: false)
                    }
                    .frame(width: 52)
                }
                .padding(14)
            }
            .frame(width: 460, height: 244)

            Text(p.detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: 480)
        }
    }

    private func staticVerticalBar(pct: CGFloat, top: Color, bottom: Color, icon: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.09))
                Rectangle()
                    .fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                    .frame(height: 102 * pct)
                    .overlay(alignment: .top) {
                        Capsule().fill(Color.white.opacity(0.92)).frame(width: 9, height: 2).padding(.top, 3)
                    }
            }
            .frame(width: 18, height: 102)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(top)
        }
    }

    private func presetEdgePill(isMedia: Bool) -> some View {
        HStack {
            if isMedia {
                Spacer()
                Image(systemName: "backward.fill").font(.system(size: 9.5))
                Spacer()
                Image(systemName: "play.fill").font(.system(size: 10))
                Spacer()
                Image(systemName: "forward.fill").font(.system(size: 9.5))
                Spacer()
            } else {
                Image(systemName: "light.max").font(.system(size: 10, weight: .semibold))
                Text("Key light").font(.system(size: 10.5, weight: .medium))
                Spacer()
                Text("\(Int(round(live.keyLightLevel * 100)))%").font(.system(size: 9.5, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(.white.opacity(0.90))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background(Capsule().fill(Color.white.opacity(0.11)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7))
    }

    @ViewBuilder
    private func presetCorner(preset: EdgePreset, isTop: Bool, isLeft: Bool) -> some View {
        switch (preset, isTop, isLeft) {
        case (.bingeWatcher, true, true):
            cornerChip(icon: "backward.end.fill", label: "Prev")
        case (.bingeWatcher, true, false):
            cornerChip(icon: "forward.end.fill", label: "Next")
        case (.bingeWatcher, false, true):
            cornerChip(icon: "speaker.slash.fill", label: "Mute")
        case (.bingeWatcher, false, false):
            cornerChip(icon: "playpause.fill", label: "Play")

        case (.productive, true, true):
            productiveAppChip(
                candidates: ["/Applications/Microsoft Word.app", "/Applications/Pages.app"],
                fallbackLetter: "W",
                color: Color(red: 0.17, green: 0.34, blue: 0.60)
            )
        case (.productive, true, false):
            productiveAppChip(
                candidates: ["/Applications/Microsoft Excel.app", "/Applications/Numbers.app"],
                fallbackLetter: "X",
                color: Color(red: 0.13, green: 0.45, blue: 0.27)
            )
        case (.productive, false, true):
            cornerChip(icon: "lock.fill", label: "Lock")
        case (.productive, false, false):
            cornerChip(icon: "camera.viewfinder", label: "Shot")

        case (.study, true, true):
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.red)
                    .frame(width: 28, height: 24)
                    .overlay(Image(systemName: "play.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white))
                Text("YouTube").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white.opacity(0.72))
            }
        case (.study, true, false):
            cornerChip(icon: "camera.viewfinder", label: "Shot")
        case (.study, false, true):
            cornerChip(icon: "lock.fill", label: "Lock")
        case (.study, false, false):
            cornerChip(icon: "playpause.fill", label: "Play")

        case (.ai, true, true):
            letterChip(letter: "C", color: Color(red: 0.85, green: 0.47, blue: 0.34), label: "Claude")
        case (.ai, true, false):
            letterChip(letter: "G", color: Color(red: 0.06, green: 0.64, blue: 0.50), label: "ChatGPT")
        case (.ai, false, true):
            cornerChip(icon: "camera.viewfinder", label: "Shot")
        case (.ai, false, false):
            cornerChip(icon: "playpause.fill", label: "Play")
        }
    }

    private func cornerChip(icon: String, label: String) -> some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.13))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                .frame(width: 26, height: 26)
                .overlay(Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white))
            Text(label).font(.system(size: 8.5, weight: .medium)).foregroundStyle(.white.opacity(0.68)).lineLimit(1)
        }
    }

    private func letterChip(letter: String, color: Color, label: String) -> some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
                .frame(width: 26, height: 26)
                .overlay(Text(letter).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white))
            Text(label).font(.system(size: 8.5, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
        }
    }

    @ViewBuilder
    private func productiveAppChip(candidates: [String], fallbackLetter: String, color: Color) -> some View {
        if let found = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            let name = URL(fileURLWithPath: found).deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "Microsoft ", with: "")
            VStack(spacing: 2) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: found))
                    .resizable()
                    .frame(width: 26, height: 26)
                Text(name).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.80)).lineLimit(1)
            }
        } else {
            cornerChip(icon: "app.dashed", label: "Your App")
        }
    }

    private func captionBlock(title: String, desc: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.primary)
            Text(desc)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
                .lineLimit(2)
        }
        .frame(height: 50, alignment: .top)
    }
}
