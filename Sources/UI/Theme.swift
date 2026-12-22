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

/// Unified trackpad preview shown in Settings:
/// - Matches the Home trackpad card with 25% thinner vertical sliders (19 pt).
/// - Continuous seamless inner glowing border around ALL 4 edges (zero corner breaks, uniform width).
/// - Bright white corner shortcut icons.
/// - Centered palm/touch-size indicator circle that scales with Max touch size.
struct InteractiveTrackpadMap: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let edgeFrac = max(0.02, min(0.15, settings.edgeWidthPercent / 100.0))
        let glowStroke = CGFloat(6 + edgeFrac * 155) // uniform seamless glow width (2% -> ~9 pt, 15% -> ~29 pt)
        let leftIsVolume = settings.swapSides

        let normPalm = max(0, min(1, (settings.palmSizeThreshold - 0.8) / (3.5 - 0.8)))
        let palmDiameter: CGFloat = 18 + CGFloat(normPalm) * 42

        ZStack {
            // Base glass trackpad surface
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(scheme == .dark ? Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.90) : Color.black.opacity(0.14))

            // SINGLE CONTINUOUS INNER GLOW (zero corner breakage, uniform width on all 4 edges)
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            EdgeControlTheme.accent.opacity(0.82),
                            (leftIsVolume ? EdgeControlTheme.brightnessTop : EdgeControlTheme.volumeTop).opacity(0.70),
                            EdgeControlTheme.accent.opacity(0.82),
                            (leftIsVolume ? EdgeControlTheme.volumeTop : EdgeControlTheme.brightnessTop).opacity(0.70),
                            EdgeControlTheme.accent.opacity(0.82)
                        ]),
                        center: .center
                    ),
                    lineWidth: glowStroke
                )
                .blur(radius: max(4, glowStroke * 0.42))
                .opacity(0.65)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            // Crisp continuous inner edge ring
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(EdgeControlTheme.accent.opacity(0.32), lineWidth: 1.0)

            // Edge-flush vertical sliders + full-width top & bottom bars
            HStack(spacing: 8) {
                VerticalGlassSlider(
                    value: leftIsVolume ? live.volumeLevel : live.brightnessLevel,
                    icon: leftIsVolume ? "speaker.wave.2.fill" : "sun.max.fill",
                    topColor: leftIsVolume ? EdgeControlTheme.volumeTop : EdgeControlTheme.brightnessTop,
                    bottomColor: leftIsVolume ? EdgeControlTheme.volumeBottom : EdgeControlTheme.brightnessBottom,
                    enabled: settings.leftEnabled,
                    active: live.activeEdge == .left
                ) { _ in }
                .frame(width: 19)
                .allowsHitTesting(false)

                VStack(spacing: 6) {
                    // Full-width top Key light capsule
                    HStack(spacing: 5) {
                        Image(systemName: "light.max")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text("Key light")
                            .font(.system(size: 9.5, weight: .medium))
                        Spacer()
                        Text("\(Int(round(live.keyLightLevel * 100)))%")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(EdgeControlTheme.keyLight)
                    }
                    .foregroundStyle(.white.opacity(settings.topEnabled ? 0.92 : 0.40))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: 20)
                    .glassCard(cornerRadius: 999)

                    Spacer(minLength: 2)

                    // Centered touch-size threshold circle
                    if settings.palmRejectionEnabled {
                        Circle()
                            .fill(EdgeControlTheme.accent.opacity(0.18))
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.80), style: StrokeStyle(lineWidth: 1.1, dash: [3, 2]))
                            )
                            .frame(width: palmDiameter, height: palmDiameter)
                            .animation(.easeOut(duration: 0.14), value: palmDiameter)
                    } else {
                        Text("\(Int(round(settings.edgeWidthPercent)))% · \(settings.activeArea.label)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                    }

                    Spacer(minLength: 2)

                    // Full-width bottom Media strip capsule
                    HStack(spacing: 0) {
                        Spacer()
                        Image(systemName: "backward.fill").font(.system(size: 8))
                        Spacer()
                        Image(systemName: "play.fill").font(.system(size: 8.5))
                        Spacer()
                        Image(systemName: "forward.fill").font(.system(size: 8))
                        Spacer()
                    }
                    .foregroundStyle(.white.opacity(settings.bottomEnabled ? 0.92 : 0.40))
                    .frame(maxWidth: .infinity)
                    .frame(height: 20)
                    .glassCard(cornerRadius: 999)
                }
                .frame(maxWidth: .infinity)

                VerticalGlassSlider(
                    value: leftIsVolume ? live.brightnessLevel : live.volumeLevel,
                    icon: leftIsVolume ? "sun.max.fill" : "speaker.wave.2.fill",
                    topColor: leftIsVolume ? EdgeControlTheme.brightnessTop : EdgeControlTheme.volumeTop,
                    bottomColor: leftIsVolume ? EdgeControlTheme.brightnessBottom : EdgeControlTheme.volumeBottom,
                    enabled: settings.rightEnabled,
                    active: live.activeEdge == .right
                ) { _ in }
                .frame(width: 19)
                .allowsHitTesting(false)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 28)

            // Corner badges styled consistently with the glass sliders
            if settings.cornersEnabled {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    cornerBadge(for: .topLeft, x: 17, y: 15)
                    cornerBadge(for: .topRight, x: w - 17, y: 15)
                    cornerBadge(for: .bottomLeft, x: 17, y: h - 15)
                    cornerBadge(for: .bottomRight, x: w - 17, y: h - 15)
                }
            }
        }
        .aspectRatio(5.0 / 3.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func cornerBadge(for corner: TrackpadCorner, x: CGFloat, y: CGFloat) -> some View {
        let action = settings.action(for: corner)
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.white.opacity(action == .doNothing ? 0.06 : 0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.white.opacity(action == .doNothing ? 0.16 : 0.34), lineWidth: 0.8)
            )
            .frame(width: 22, height: 19)
            .overlay(
                Image(systemName: action.symbolName)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(action == .doNothing ? Color.white.opacity(0.45) : Color.white.opacity(0.95))
            )
            .position(x: x, y: y)
    }
}

/// Smooth translucent fade separating the pinned trackpad preview from the scrolling Settings list.
struct SettingsTopFade: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: [
                (scheme == .dark ? EdgeControlTheme.obsidian : Color(red: 0.95, green: 0.96, blue: 0.98)).opacity(0.85),
                .clear
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 18)
        .allowsHitTesting(false)
    }
}
