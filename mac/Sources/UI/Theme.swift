import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Motion Pad palette: Sky/Electric Blue accent, Brightness Blue, Mint Emerald Volume, Soft Ice Key Light.
enum MotionPadTheme {
    static let accent = Color(red: 0.258, green: 0.706, blue: 1.00)           // Sky Electric Blue #42B4FF
    static let brightnessTop = Color(red: 0.36, green: 0.78, blue: 1.00)     // Sky Blue #5CC8FF
    static let brightnessBottom = Color(red: 0.18, green: 0.49, blue: 0.96)  // Cobalt #2F7CF6
    static let volumeTop = Color(red: 0.20, green: 0.83, blue: 0.60)         // Mint Emerald #34D399
    static let volumeBottom = Color(red: 0.02, green: 0.59, blue: 0.41)      // Deep Emerald #059669
    static let keyLight = Color(red: 0.30, green: 0.66, blue: 0.96)          // Adaptive Ice Blue

    static let obsidian = Color(red: 0.06, green: 0.07, blue: 0.10)
    static let lightCanvas = Color(red: 0.95, green: 0.96, blue: 0.98)
    static let cardDark = Color.white.opacity(0.08)
    static let cardLight = Color.black.opacity(0.05)
    static let strokeDark = Color.white.opacity(0.15)
    static let strokeLight = Color.black.opacity(0.11)
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(scheme == .dark ? MotionPadTheme.cardDark : MotionPadTheme.cardLight)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(scheme == .dark ? MotionPadTheme.strokeDark : MotionPadTheme.strokeLight, lineWidth: 0.8)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}

/// Renders the bundled Motion Pad app icon with continuous macOS corner rounding.
struct MotionPadAppIconView: View {
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
               let nsImg = NSImage(contentsOf: url) {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
            } else {
                Image(systemName: "rectangle.inset.filled")
                    .font(.system(size: size * 0.78, weight: .semibold))
                    .foregroundStyle(MotionPadTheme.accent)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Flowing indigo/blue/emerald ribbons backdrop blended cleanly over native vibrancy in popovers.
struct RibbonsBackdrop: View {
    var isPopover: Bool = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if isPopover {
                WallpaperBackdrop(material: .popover)
            } else {
                (scheme == .dark ? MotionPadTheme.obsidian : MotionPadTheme.lightCanvas)
            }

            RadialGradient(
                colors: [
                    Color(red: 0.10, green: 0.32, blue: 0.58).opacity(isPopover ? (scheme == .dark ? 0.32 : 0.14) : (scheme == .dark ? 0.52 : 0.20)),
                    .clear
                ],
                center: .topLeading,
                startRadius: 10,
                endRadius: 270
            )

            RadialGradient(
                colors: [
                    Color(red: 0.06, green: 0.38, blue: 0.36).opacity(isPopover ? (scheme == .dark ? 0.30 : 0.12) : (scheme == .dark ? 0.50 : 0.18)),
                    .clear
                ],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 280
            )

            RadialGradient(
                colors: [
                    Color(red: 0.14, green: 0.32, blue: 0.56).opacity(isPopover ? (scheme == .dark ? 0.20 : 0.08) : (scheme == .dark ? 0.34 : 0.12)),
                    .clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: 220
            )
        }
    }
}

struct WallpaperBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
    }
}

/// Native macOS switch style with flush-left label and flush-right switch.
struct AccentSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(MotionPadTheme.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Interactive vertical glass slider matching the Motion Pad UI with full accessibility support.
struct VerticalGlassSlider: View {
    let label: String
    let value: Double
    let icon: String
    let topColor: Color
    let bottomColor: Color
    let enabled: Bool
    let active: Bool
    var onChange: (Double) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        label: String = "Level",
        value: Double,
        icon: String,
        topColor: Color,
        bottomColor: Color,
        enabled: Bool,
        active: Bool,
        onChange: @escaping (Double) -> Void
    ) {
        self.label = label
        self.value = value
        self.icon = icon
        self.topColor = topColor
        self.bottomColor = bottomColor
        self.enabled = enabled
        self.active = active
        self.onChange = onChange
    }

    var body: some View {
        let clamped = max(0, min(1, value))
        let pctInt = Int(round(clamped * 100))

        VStack(spacing: 5) {
            Text("\(pctInt)")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(active ? topColor : .secondary)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [topColor, bottomColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: h * clamped)
                        .overlay(alignment: .top) {
                            if clamped > 0.08 {
                                Capsule()
                                    .fill(Color.white.opacity(0.92))
                                    .frame(width: 12, height: 3)
                                    .padding(.top, 5)
                            }
                        }
                }
                .clipShape(Capsule())
                .shadow(color: topColor.opacity(active ? 0.45 : 0.16), radius: active ? 8 : 3)
                .overlay(
                    Capsule()
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12), lineWidth: 0.7)
                )
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let pct = 1.0 - max(0, min(1, gesture.location.y / h))
                            onChange(pct)
                        }
                )
            }
            .frame(width: 26)

            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(enabled ? topColor : .secondary)
        }
        .opacity(enabled ? 1 : 0.35)
        .scaleEffect(
            x: (!reduceMotion && active && (clamped >= 0.999 || clamped <= 0.001)) ? 0.92 : (!reduceMotion && active ? 1.04 : 1.0),
            y: (!reduceMotion && active && (clamped >= 0.999 || clamped <= 0.001)) ? 1.08 : (!reduceMotion && active ? 1.04 : 1.0),
            anchor: clamped <= 0.001 ? .top : .bottom
        )
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.46), value: active && (clamped >= 0.999 || clamped <= 0.001))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: active)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(enabled ? "\(pctInt) percent" : "Disabled")
        .accessibilityAdjustableAction { direction in
            guard enabled else { return }
            switch direction {
            case .increment: onChange(min(1.0, clamped + 1.0 / 16.0))
            case .decrement: onChange(max(0.0, clamped - 1.0 / 16.0))
            @unknown default: break
            }
        }
    }
}

/// Full-width scrubbable capsule slider with adaptive Light/Dark contrast and VoiceOver adjustability.
struct CapsuleSlider: View {
    let icon: String
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    @Environment(\.colorScheme) private var scheme

    private var normalized: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    private func labelOverlay(foreground: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(foreground)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(foreground)
            Spacer()
            Text(valueText)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(foreground)
        }
        .padding(.horizontal, 13)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let fillW = max(0, w * normalized)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                Rectangle()
                    .fill(MotionPadTheme.accent)
                    .frame(width: fillW)

                // Adaptive contrast: dark/primary on unfilled track, crisp white on accent fill.
                labelOverlay(foreground: scheme == .dark ? .white.opacity(0.92) : .primary)
                labelOverlay(foreground: .white)
                    .mask(
                        HStack(spacing: 0) {
                            Rectangle().frame(width: fillW)
                            Spacer(minLength: 0)
                        }
                    )
            }
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.12), lineWidth: 0.8)
            )
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let pct = max(0, min(1, gesture.location.x / max(1, w)))
                        value = range.lowerBound + pct * (range.upperBound - range.lowerBound)
                    }
            )
        }
        .frame(height: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20.0
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

/// Interactive trackpad map shared between Home and Settings:
/// - Drag left/right bars to adjust Volume & Brightness directly.
/// - Drag Key Light bar (when hardware supports it) or click Media strip buttons.
/// - Click any corner badge to configure it, hover for summary, right-click for quick actions, or drop an app/URL.
/// - Visualizes activeArea start zones on Left/Right edges and optional edge glow / palm circle in Settings.
private final class TrackpadHoverModel: ObservableObject {
    @Published var hoveredCorner: TrackpadCorner?
}

struct InteractiveTrackpadMap: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    var showEdgeGlow: Bool = true
    var showPalmCircle: Bool = false
    var large: Bool = false
    var onSelectCorner: ((TrackpadCorner) -> Void)? = nil
    var onOpenEdgeSettings: ((TrackpadEdge) -> Void)? = nil
    var onAdjustVolume: ((Double) -> Void)? = nil
    var onAdjustBrightness: ((Double) -> Void)? = nil
    var onAdjustKeyLight: ((Double) -> Void)? = nil
    var onMediaPrev: (() -> Void)? = nil
    var onMediaPlayPause: (() -> Void)? = nil
    var onMediaNext: (() -> Void)? = nil
    var onDropCornerItem: ((TrackpadCorner, NSItemProvider) -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @StateObject private var hoverModel = TrackpadHoverModel()

    var body: some View {
        let edgeFrac = max(0.02, min(0.15, settings.edgeWidthPercent / 100.0))
        let glowStroke = CGFloat((large ? 8 : 5) + edgeFrac * (large ? 200 : 135))
        let leftIsVolume = settings.swapSides
        let padRadius: CGFloat = large ? 26 : 20
        let colWidth: CGFloat = large ? 40 : 26
        let innerPad: CGFloat = large ? 15 : 10
        let colSpacing: CGFloat = large ? 8 : 4

        let normPalm = max(0, min(1, (settings.palmSizeThreshold - 0.8) / (3.5 - 0.8)))
        let palmDiameter: CGFloat = large
            ? (26 + CGFloat(normPalm) * 58)
            : (16 + CGFloat(normPalm) * 32)

        ZStack {
            RoundedRectangle(cornerRadius: padRadius, style: .continuous)
                .fill(scheme == .dark ? MotionPadTheme.cardDark : MotionPadTheme.cardLight)

            if showEdgeGlow {
                RoundedRectangle(cornerRadius: padRadius, style: .continuous)
                    .strokeBorder(
                        MotionPadTheme.accent.opacity(0.90),
                        lineWidth: glowStroke
                    )
                    .blur(radius: max(large ? 8 : 5, glowStroke * 0.45))
                    .opacity(0.85)
                    .clipShape(RoundedRectangle(cornerRadius: padRadius, style: .continuous))
            }

            RoundedRectangle(cornerRadius: padRadius, style: .continuous)
                .strokeBorder(scheme == .dark ? MotionPadTheme.strokeDark : MotionPadTheme.strokeLight, lineWidth: 1.0)

            HStack(alignment: .center, spacing: large ? 14 : 8) {
                // Left column: Top-Left corner + Left vertical slider + Bottom-Left corner
                VStack(spacing: colSpacing) {
                    if settings.cornersEnabled {
                        cornerBadge(for: .topLeft)
                    }
                    compactVerticalSlider(
                        edge: .left,
                        title: leftIsVolume ? "Volume" : "Brightness",
                        value: leftIsVolume ? live.volumeLevel : live.brightnessLevel,
                        icon: leftIsVolume ? "speaker.wave.2.fill" : "sun.max.fill",
                        topColor: leftIsVolume ? MotionPadTheme.volumeTop : MotionPadTheme.brightnessTop,
                        bottomColor: leftIsVolume ? MotionPadTheme.volumeBottom : MotionPadTheme.brightnessBottom,
                        enabled: settings.leftEnabled,
                        active: live.activeEdge == .left,
                        onChange: leftIsVolume ? onAdjustVolume : onAdjustBrightness
                    )
                    if settings.cornersEnabled {
                        cornerBadge(for: .bottomLeft)
                    }
                }
                .frame(width: colWidth)

                // Center column: Top & Bottom bars (swappable) + status / palm circle
                VStack(spacing: 0) {
                    if settings.swapTopBottom {
                        compactMediaBar(edge: .top, enabled: settings.topEnabled)
                    } else {
                        compactKeyLightBar(edge: .top, enabled: settings.topEnabled)
                    }

                    Spacer(minLength: large ? 8 : 4)

                    if showPalmCircle && settings.palmRejectionEnabled {
                        VStack(spacing: large ? 6 : 3) {
                            Circle()
                                .fill(MotionPadTheme.accent.opacity(0.18))
                                .overlay(
                                    Circle()
                                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.82) : MotionPadTheme.accent, style: StrokeStyle(lineWidth: large ? 1.4 : 1.1, dash: [4, 3]))
                                )
                                .frame(width: palmDiameter, height: palmDiameter)
                                .animation(.easeOut(duration: 0.14), value: palmDiameter)
                            Text("Max touch \(String(format: "%.1f", settings.palmSizeThreshold))")
                                .font(.system(size: large ? 11.5 : 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            if large {
                                Text(centerStatusText)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(live.connectedTrackpadCount == 0 ? Color.orange : (live.activeEdge != nil ? MotionPadTheme.accent : .primary))
                                    .lineLimit(1)
                                Text("\(Int(round(settings.edgeWidthPercent)))% edge · \(settings.activeArea.label)")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Palm rejection threshold")
                        .accessibilityValue(String(format: "%.1f", settings.palmSizeThreshold))
                    } else {
                        VStack(spacing: large ? 4 : 2) {
                            Text(centerStatusText)
                                .font(.system(size: large ? 14 : 11, weight: .semibold))
                                .foregroundStyle(live.connectedTrackpadCount == 0 ? Color.orange : (live.activeEdge != nil ? MotionPadTheme.accent : .primary))
                                .lineLimit(1)
                            Text("\(Int(round(settings.edgeWidthPercent)))% edge · \(settings.activeArea.label)")
                                .font(.system(size: large ? 11.5 : 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: large ? 8 : 4)

                    if settings.swapTopBottom {
                        compactKeyLightBar(edge: .bottom, enabled: settings.bottomEnabled)
                    } else {
                        compactMediaBar(edge: .bottom, enabled: settings.bottomEnabled)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right column: Top-Right corner + Right vertical slider + Bottom-Right corner
                VStack(spacing: colSpacing) {
                    if settings.cornersEnabled {
                        cornerBadge(for: .topRight)
                    }
                    compactVerticalSlider(
                        edge: .right,
                        title: leftIsVolume ? "Brightness" : "Volume",
                        value: leftIsVolume ? live.brightnessLevel : live.volumeLevel,
                        icon: leftIsVolume ? "sun.max.fill" : "speaker.wave.2.fill",
                        topColor: leftIsVolume ? MotionPadTheme.brightnessTop : MotionPadTheme.volumeTop,
                        bottomColor: leftIsVolume ? MotionPadTheme.brightnessBottom : MotionPadTheme.volumeBottom,
                        enabled: settings.rightEnabled,
                        active: live.activeEdge == .right,
                        onChange: leftIsVolume ? onAdjustBrightness : onAdjustVolume
                    )
                    if settings.cornersEnabled {
                        cornerBadge(for: .bottomRight)
                    }
                }
                .frame(width: colWidth)
            }
            .padding(innerPad)
        }
        .aspectRatio(5.0 / 3.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: padRadius, style: .continuous))
    }

    private var centerStatusText: String {
        if live.connectedTrackpadCount == 0 {
            return "No trackpad detected"
        }
        if !settings.isEnabled {
            return "Motion Pad paused"
        }
        return live.activeStatusText
    }

    private func compactKeyLightBar(edge: TrackpadEdge, enabled: Bool) -> some View {
        let available = live.keyLightAvailable
        let clamped = max(0, min(1, live.keyLightLevel))
        let pct = Int(round(clamped * 100))

        return GeometryReader { geo in
            let w = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08))
                if available && enabled {
                    Capsule()
                        .fill(MotionPadTheme.keyLight.opacity(0.26))
                        .frame(width: max(0, w * clamped))
                }
                HStack(spacing: large ? 8 : 5) {
                    Image(systemName: "light.max")
                        .font(.system(size: large ? 13 : 10, weight: .semibold))
                    Text("Key light")
                        .font(.system(size: large ? 12.5 : 10.5, weight: .medium))
                    Spacer()
                    Text(available ? "\(pct)%" : "N/A")
                        .font(.system(size: large ? 12 : 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(available ? .primary : .secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle((enabled && available) ? .primary : .secondary)
                .padding(.horizontal, large ? 14 : 10)
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.12), lineWidth: 0.7))
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard available, enabled, let onAdjustKeyLight else { return }
                        onAdjustKeyLight(max(0, min(1, gesture.location.x / w)))
                    }
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: large ? 34 : 24)
        .opacity(enabled ? 1 : 0.45)
        .help(available ? "Drag to adjust keyboard backlight" : "No backlit Apple keyboard detected")
        .contextMenu {
            edgeContextMenu(for: edge)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Keyboard backlight")
        .accessibilityValue(available ? (enabled ? "\(pct) percent" : "Disabled") : "Unavailable")
        .accessibilityAdjustableAction { dir in
            guard available, enabled, let onAdjustKeyLight else { return }
            switch dir {
            case .increment: onAdjustKeyLight(min(1, clamped + 1.0 / 16.0))
            case .decrement: onAdjustKeyLight(max(0, clamped - 1.0 / 16.0))
            @unknown default: break
            }
        }
    }

    private func compactMediaBar(edge: TrackpadEdge, enabled: Bool) -> some View {
        HStack(spacing: 0) {
            Spacer()
            Button {
                onMediaPrev?()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: large ? 13 : 10))
                    .frame(width: large ? 40 : 28, height: large ? 30 : 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous track")
            .help("Previous track")

            Spacer()

            Button {
                onMediaPlayPause?()
            } label: {
                Image(systemName: "playpause.fill")
                    .font(.system(size: large ? 14 : 10.5))
                    .frame(width: large ? 46 : 32, height: large ? 30 : 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play or Pause")
            .help(settings.slideToSeek ? "Media strip (Slide to seek · Tap play/pause)" : "Media strip (Swipe to skip · Tap play/pause)")

            Spacer()

            Button {
                onMediaNext?()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: large ? 13 : 10))
                    .frame(width: large ? 40 : 28, height: large ? 30 : 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next track")
            .help("Next track")

            Spacer()
        }
        .foregroundStyle(enabled ? .primary : .secondary)
        .frame(maxWidth: .infinity)
        .frame(height: large ? 34 : 24)
        .background(Capsule().fill(scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)))
        .overlay(Capsule().strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.12), lineWidth: 0.7))
        .opacity(enabled ? 1 : 0.45)
        .contextMenu {
            edgeContextMenu(for: edge)
        }
    }

    private func compactVerticalSlider(
        edge: TrackpadEdge,
        title: String,
        value: Double,
        icon: String,
        topColor: Color,
        bottomColor: Color,
        enabled: Bool,
        active: Bool,
        onChange: ((Double) -> Void)?
    ) -> some View {
        let clamped = max(0, min(1, value))
        let pctInt = Int(round(clamped * 100))
        let activeFrac = CGFloat(settings.activeArea.maxStartY)

        return VStack(spacing: large ? 5 : 3) {
            Text("\(pctInt)")
                .font(.system(size: large ? 12 : 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(active ? topColor : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: large ? 38 : 26)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))

                    // Dimmed region outside activeArea start zone
                    if activeFrac < 0.99 {
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(Color.gray.opacity(scheme == .dark ? 0.14 : 0.10))
                                .frame(height: h * (1.0 - activeFrac))
                                .overlay(alignment: .bottom) {
                                    Rectangle()
                                        .fill(Color.white.opacity(0.45))
                                        .frame(height: 1)
                                }
                            Spacer(minLength: 0)
                        }
                    }

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [topColor, bottomColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: h * clamped)
                        .overlay(alignment: .top) {
                            if clamped > 0.08 {
                                Capsule()
                                    .fill(Color.white.opacity(0.92))
                                    .frame(width: large ? 14 : 8, height: large ? 3 : 2)
                                    .padding(.top, large ? 5 : 3)
                            }
                        }
                }
                .clipShape(Capsule())
                .shadow(color: active ? topColor.opacity(0.45) : .clear, radius: 6)
                .overlay(
                    Capsule()
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.14), lineWidth: 0.7)
                )
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard let onChange else { return }
                            let pct = 1.0 - max(0, min(1, gesture.location.y / h))
                            onChange(pct)
                        }
                )
            }
            .frame(width: large ? 28 : 18)

            Image(systemName: icon)
                .font(.system(size: large ? 13 : 10, weight: .semibold))
                .foregroundStyle(enabled ? topColor : .secondary)
        }
        .opacity(enabled ? 1 : 0.35)
        .help("\(title): \(pctInt)% — Drag to adjust, right-click for options")
        .contextMenu {
            edgeContextMenu(for: edge)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) (\(edge.rawValue) edge)")
        .accessibilityValue(enabled ? "\(pctInt) percent" : "Disabled")
        .accessibilityAdjustableAction { direction in
            guard enabled, let onChange else { return }
            switch direction {
            case .increment: onChange(min(1, clamped + 1.0 / 16.0))
            case .decrement: onChange(max(0, clamped - 1.0 / 16.0))
            @unknown default: break
            }
        }
    }

    @ViewBuilder
    private func edgeContextMenu(for edge: TrackpadEdge) -> some View {
        switch edge {
        case .left, .right:
            let isEnabled = (edge == .left) ? settings.leftEnabled : settings.rightEnabled
            Button(isEnabled ? "Disable \(edge.rawValue.capitalized) Edge" : "Enable \(edge.rawValue.capitalized) Edge") {
                if edge == .left { settings.leftEnabled.toggle() } else { settings.rightEnabled.toggle() }
                settings.markCustomized()
            }
            Button("Swap Volume & Brightness") {
                settings.swapSides.toggle()
                settings.markCustomized()
            }
        case .top, .bottom:
            let isEnabled = (edge == .top) ? settings.topEnabled : settings.bottomEnabled
            let isMedia = (edge == .top) ? settings.swapTopBottom : !settings.swapTopBottom
            Button(isEnabled ? "Disable \(edge.rawValue.capitalized) Edge" : "Enable \(edge.rawValue.capitalized) Edge") {
                if edge == .top { settings.topEnabled.toggle() } else { settings.bottomEnabled.toggle() }
                settings.markCustomized()
            }
            Button("Swap Media & Key Light") {
                settings.swapTopBottom.toggle()
                settings.markCustomized()
            }
            if isMedia {
                Button(settings.slideToSeek ? "Switch to Swipe to Skip" : "Switch to Slide to Seek") {
                    settings.slideToSeek.toggle()
                    settings.markCustomized()
                }
            }
        }
        if let onOpenEdgeSettings {
            Divider()
            Button("Edge Settings…") {
                onOpenEdgeSettings(edge)
            }
        }
    }

    private func cornerNeedsSetup(_ corner: TrackpadCorner) -> Bool {
        let action = settings.action(for: corner)
        switch action {
        case .customShortcut:
            return settings.customShortcut(for: corner) == nil
        case .openApp:
            return settings.customAppPath(for: corner) == nil
        case .openURL:
            return !AppSettings.isValidURLInput(settings.customURL(for: corner))
        default:
            return false
        }
    }

    private func cornerBadge(for corner: TrackpadCorner) -> some View {
        let action = settings.action(for: corner)
        let isHovered = hoverModel.hoveredCorner == corner
        let needsSetup = cornerNeedsSetup(corner)
        let subtitle = settings.cornerDisplaySubtitle(for: corner)

        let greyFill = scheme == .dark
            ? Color.white.opacity(isHovered ? 0.22 : (action == .doNothing ? 0.06 : 0.14))
            : Color.black.opacity(isHovered ? 0.15 : (action == .doNothing ? 0.05 : 0.09))
        let border = isHovered
            ? MotionPadTheme.accent.opacity(0.9)
            : (scheme == .dark
                ? Color.white.opacity(action == .doNothing ? 0.12 : 0.24)
                : Color.black.opacity(action == .doNothing ? 0.09 : 0.15))
        let fg = scheme == .dark
            ? Color.white.opacity(action == .doNothing ? 0.48 : 0.94)
            : Color.black.opacity(action == .doNothing ? 0.42 : 0.85)

        let badgeSize: CGFloat = large ? 36 : 24
        let badgeRadius: CGFloat = large ? 10 : 6.5

        return Button {
            onSelectCorner?(corner)
        } label: {
            RoundedRectangle(cornerRadius: badgeRadius, style: .continuous)
                .fill(greyFill)
                .overlay(
                    RoundedRectangle(cornerRadius: badgeRadius, style: .continuous)
                        .strokeBorder(border, lineWidth: isHovered ? 1.3 : 0.8)
                )
                .frame(width: badgeSize, height: badgeSize)
                .overlay(
                    Image(systemName: action.symbolName)
                        .font(.system(size: large ? 14 : 10, weight: .semibold))
                        .foregroundStyle(fg)
                )
                .overlay(alignment: .topTrailing) {
                    if needsSetup {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: large ? 8 : 6, height: large ? 8 : 6)
                            .offset(x: 2, y: -2)
                    }
                }
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoverModel.hoveredCorner = over ? corner : (hoverModel.hoveredCorner == corner ? nil : hoverModel.hoveredCorner)
        }
        .help("\(corner.label): \(subtitle)\(needsSetup ? " (needs setup)" : "") — Click to configure")
        .accessibilityLabel("\(corner.label) corner")
        .accessibilityValue(needsSetup ? "\(action.label), unset" : subtitle)
        .accessibilityHint("Click to configure double-tap action")
        .onDrop(of: [.fileURL, .url], isTargeted: nil) { providers in
            guard let provider = providers.first, let onDropCornerItem else { return false }
            onDropCornerItem(corner, provider)
            return true
        }
        .contextMenu {
            Text("\(corner.label): \(subtitle)")
            Divider()
            ForEach([CornerAction.mute, .playPause, .nextTrack, .previousTrack, .missionControl, .lockScreen, .screenshotSelection, .doNothing]) { quick in
                Button(quick.label) {
                    settings.setAction(quick, for: corner)
                    settings.markCustomized()
                }
            }
            if onSelectCorner != nil {
                Divider()
                Button("Configure \(corner.label)…") {
                    onSelectCorner?(corner)
                }
            }
        }
    }
}

/// Smooth translucent fade separating a header preview from scrolling controls.
struct SettingsTopFade: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: [
                (scheme == .dark ? MotionPadTheme.obsidian : MotionPadTheme.lightCanvas).opacity(0.85),
                .clear
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 18)
        .allowsHitTesting(false)
    }
}
