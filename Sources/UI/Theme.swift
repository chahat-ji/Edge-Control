import AppKit
import SwiftUI

/// Original Edge Control palette: Electric Indigo, Sky Blue, Mint Emerald, and Soft Lavender.
enum EdgeControlTheme {
    static let accent = Color(red: 0.43, green: 0.39, blue: 1.00)            // Electric Indigo #6E63FF
    static let brightnessTop = Color(red: 0.36, green: 0.78, blue: 1.00)     // Sky Blue #5CC8FF
    static let brightnessBottom = Color(red: 0.18, green: 0.49, blue: 0.96)  // Cobalt #2F7CF6
    static let volumeTop = Color(red: 0.20, green: 0.83, blue: 0.60)         // Mint Emerald #34D399
    static let volumeBottom = Color(red: 0.02, green: 0.59, blue: 0.41)      // Deep Emerald #059669
    static let keyLight = Color(red: 0.77, green: 0.71, blue: 0.99)          // Soft Lavender #C4B5FD

    static let obsidian = Color(red: 0.06, green: 0.07, blue: 0.10)
    static let cardDark = Color.white.opacity(0.075)
    static let cardLight = Color.black.opacity(0.055)
    static let strokeDark = Color.white.opacity(0.14)
    static let strokeLight = Color.black.opacity(0.10)
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(scheme == .dark ? EdgeControlTheme.cardDark : EdgeControlTheme.cardLight)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(scheme == .dark ? EdgeControlTheme.strokeDark : EdgeControlTheme.strokeLight, lineWidth: 0.8)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}

/// Zero-asset flowing indigo/blue/emerald ribbons backdrop.
struct RibbonsBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            (scheme == .dark ? EdgeControlTheme.obsidian : Color(red: 0.95, green: 0.96, blue: 0.98))

            RadialGradient(
                colors: [
                    Color(red: 0.25, green: 0.22, blue: 0.62).opacity(scheme == .dark ? 0.55 : 0.22),
                    .clear
                ],
                center: .topLeading,
                startRadius: 10,
                endRadius: 270
            )

            RadialGradient(
                colors: [
                    Color(red: 0.06, green: 0.38, blue: 0.36).opacity(scheme == .dark ? 0.50 : 0.20),
                    .clear
                ],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 280
            )

            RadialGradient(
                colors: [
                    Color(red: 0.14, green: 0.32, blue: 0.56).opacity(scheme == .dark ? 0.34 : 0.14),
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
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct AccentSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    configuration.isOn.toggle()
                }
            } label: {
                Capsule()
                    .fill(configuration.isOn ? EdgeControlTheme.accent : Color.gray.opacity(0.42))
                    .frame(width: 36, height: 21)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 17, height: 17)
                            .padding(2)
                            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    }
            }
            .buttonStyle(.plain)
        }
    }
}

/// Interactive vertical glass slider matching the Edge Control UI.
struct VerticalGlassSlider: View {
    let value: Double
    let icon: String
    let topColor: Color
    let bottomColor: Color
    let enabled: Bool
    let active: Bool
    var onChange: (Double) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let clamped = max(0, min(1, value))
        VStack(spacing: 5) {
            Text("\(Int(round(clamped * 100)))")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(active ? topColor : .secondary)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                let fillH = max(12, h * clamped)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [topColor, bottomColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: fillH)
                        .shadow(color: topColor.opacity(active ? 0.55 : 0.25), radius: active ? 8 : 3)
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Color.white.opacity(0.92))
                                .frame(width: 12, height: 3)
                                .padding(.top, 5)
                        }
                    Capsule()
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10), lineWidth: 0.7)
                }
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
        .scaleEffect(active ? 1.05 : 1.0)
        .animation(.easeOut(duration: 0.12), value: active)
    }
}

/// Full-width scrubbable capsule slider for Sensitivity, Edge Width, and Palm Size.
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

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let fillW = max(14, w * normalized)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [EdgeControlTheme.accent.opacity(0.42), EdgeControlTheme.accent.opacity(0.22)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillW)
                Capsule()
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10), lineWidth: 0.8)

                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(EdgeControlTheme.accent)
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(valueText)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 13)
            }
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
    }
}

/// Polished 5:3 visual trackpad map shown in Settings:
/// - Constant thin outer edge strips with Volume/Brightness/Key Light/Media icons.
/// - Inner-glowing brand-color edge shadow scaling dynamically from 2% to 15% width.
/// - Bright white corner shortcut icons.
/// - Centered palm/touch-size indicator circle that resizes with the Max touch size slider.
struct InteractiveTrackpadMap: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edgeFrac = max(0.02, min(0.15, settings.edgeWidthPercent / 100.0))
            let glowDepthX = max(8, w * edgeFrac * 1.45)
            let glowDepthY = max(7, h * edgeFrac * 1.45)
            let activeFrac = CGFloat(settings.activeArea.maxStartY)
            let activeH = h * activeFrac

            let leftIsVolume = settings.swapSides
            let leftColor = leftIsVolume ? EdgeControlTheme.volumeTop : EdgeControlTheme.brightnessTop
            let rightColor = leftIsVolume ? EdgeControlTheme.brightnessTop : EdgeControlTheme.volumeTop
            let leftIcon = leftIsVolume ? "speaker.wave.2.fill" : "sun.max.fill"
            let rightIcon = leftIsVolume ? "sun.max.fill" : "speaker.wave.2.fill"

            // Circle diameter mapped cleanly from palm threshold (0.8...3.5 -> 20...66 pt)
            let normPalm = max(0, min(1, (settings.palmSizeThreshold - 0.8) / (3.5 - 0.8)))
            let palmDiameter: CGFloat = 20 + CGFloat(normPalm) * 46

            ZStack {
                // Base trackpad glass surface
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(scheme == .dark ? Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.88) : Color.black.opacity(0.16))

                // INNER GLOW: Left edge (clipped to activeArea height)
                if settings.leftEnabled {
                    LinearGradient(
                        colors: [
                            EdgeControlTheme.accent.opacity(live.activeEdge == .left ? 0.85 : 0.58),
                            leftColor.opacity(0.28),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: glowDepthX, height: activeH)
                    .position(x: glowDepthX / 2, y: h - activeH / 2)
                }

                // INNER GLOW: Right edge (clipped to activeArea height)
                if settings.rightEnabled {
                    LinearGradient(
                        colors: [
                            EdgeControlTheme.accent.opacity(live.activeEdge == .right ? 0.85 : 0.58),
                            rightColor.opacity(0.28),
                            .clear
                        ],
                        startPoint: .trailing,
                        endPoint: .leading
                    )
                    .frame(width: glowDepthX, height: activeH)
                    .position(x: w - glowDepthX / 2, y: h - activeH / 2)
                }

                // INNER GLOW: Top edge
                if settings.topEnabled {
                    LinearGradient(
                        colors: [
                            EdgeControlTheme.accent.opacity(live.activeEdge == .top ? 0.85 : 0.48),
                            EdgeControlTheme.keyLight.opacity(0.22),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(width: w * 0.68, height: glowDepthY)
                    .position(x: w / 2, y: glowDepthY / 2)
                }

                // INNER GLOW: Bottom edge
                if settings.bottomEnabled {
                    LinearGradient(
                        colors: [
                            EdgeControlTheme.accent.opacity(live.activeEdge == .bottom ? 0.85 : 0.52),
                            EdgeControlTheme.accent.opacity(0.18),
                            .clear
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                    .frame(width: w * 0.68, height: glowDepthY)
                    .position(x: w / 2, y: h - glowDepthY / 2)
                }

                // Constant thin outer edge strips with icons
                if settings.leftEnabled {
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(leftColor.opacity(0.95))
                            .frame(width: 3, height: max(22, activeH * 0.48))
                        Image(systemName: leftIcon)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .position(x: 11, y: h - activeH / 2)
                }

                if settings.rightEnabled {
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(rightColor.opacity(0.95))
                            .frame(width: 3, height: max(22, activeH * 0.48))
                        Image(systemName: rightIcon)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .position(x: w - 11, y: h - activeH / 2)
                }

                if settings.topEnabled {
                    HStack(spacing: 5) {
                        Image(systemName: "light.max")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.90))
                        Capsule()
                            .fill(EdgeControlTheme.keyLight.opacity(0.92))
                            .frame(width: 44, height: 3)
                    }
                    .position(x: w / 2, y: 10)
                }

                if settings.bottomEnabled {
                    HStack(spacing: 5) {
                        Image(systemName: "music.note")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.90))
                        Capsule()
                            .fill(EdgeControlTheme.accent.opacity(0.95))
                            .frame(width: 44, height: 3)
                    }
                    .position(x: w / 2, y: h - 10)
                }

                // Bright white corner icons
                if settings.cornersEnabled {
                    cornerBadge(for: .topLeft, x: 18, y: 18)
                    cornerBadge(for: .topRight, x: w - 18, y: 18)
                    cornerBadge(for: .bottomLeft, x: 18, y: h - 18)
                    cornerBadge(for: .bottomRight, x: w - 18, y: h - 18)
                }

                // Centered touch-size threshold circle (resizes with Max touch size slider)
                VStack(spacing: 5) {
                    if settings.palmRejectionEnabled {
                        Circle()
                            .fill(EdgeControlTheme.accent.opacity(0.18))
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.1, dash: [3, 2]))
                            )
                            .frame(width: palmDiameter, height: palmDiameter)
                            .animation(.easeOut(duration: 0.14), value: palmDiameter)
                    }
                    Text("\(Int(round(settings.edgeWidthPercent)))% · \(settings.activeArea.label)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                }

                // Crisp outer glass border
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .aspectRatio(5.0 / 3.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
    }

    private func cornerBadge(for corner: TrackpadCorner, x: CGFloat, y: CGFloat) -> some View {
        let action = settings.action(for: corner)
        return Circle()
            .fill(Color.white.opacity(action == .doNothing ? 0.10 : 0.18))
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(action == .doNothing ? 0.20 : 0.42), lineWidth: 0.8)
            )
            .frame(width: 22, height: 22)
            .overlay(
                Image(systemName: action.symbolName)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(action == .doNothing ? Color.white.opacity(0.45) : Color.white.opacity(0.96))
            )
            .position(x: x, y: y)
    }
}
