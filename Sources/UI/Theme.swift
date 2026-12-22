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

/// Live visual trackpad map shown in Settings: dynamically renders glowing edge widths,
/// active area height, swapped sides, corner actions, and a real-time touch pointer dot.
struct InteractiveTrackpadMap: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edgeFrac = max(0.05, min(0.15, settings.edgeWidthPercent / 100.0))
            let sideW = w * edgeFrac
            let topH = h * edgeFrac
            let activeFrac = CGFloat(settings.activeArea.maxStartY)
            let activeH = h * activeFrac

            let leftIsVolume = settings.swapSides
            let leftColor = leftIsVolume ? EdgeControlTheme.volumeTop : EdgeControlTheme.brightnessTop
            let rightColor = leftIsVolume ? EdgeControlTheme.brightnessTop : EdgeControlTheme.volumeTop

            ZStack {
                // Base trackpad glass surface
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(scheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.14), lineWidth: 1)
                    )

                // Left glowing edge zone (respects active area height)
                if settings.leftEnabled {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(leftColor.opacity(live.activeEdge == .left ? 0.65 : 0.32))
                        .frame(width: max(8, sideW), height: activeH)
                        .shadow(color: leftColor.opacity(live.activeEdge == .left ? 0.9 : 0.55), radius: live.activeEdge == .left ? 10 : 5)
                        .position(x: max(8, sideW) / 2 + 2, y: h - activeH / 2)
                }

                // Right glowing edge zone (respects active area height)
                if settings.rightEnabled {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(rightColor.opacity(live.activeEdge == .right ? 0.65 : 0.32))
                        .frame(width: max(8, sideW), height: activeH)
                        .shadow(color: rightColor.opacity(live.activeEdge == .right ? 0.9 : 0.55), radius: live.activeEdge == .right ? 10 : 5)
                        .position(x: w - max(8, sideW) / 2 - 2, y: h - activeH / 2)
                }

                // Top glowing edge zone (Key Light)
                if settings.topEnabled {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(EdgeControlTheme.keyLight.opacity(live.activeEdge == .top ? 0.65 : 0.28))
                        .frame(width: w * 0.58, height: max(7, topH))
                        .shadow(color: EdgeControlTheme.keyLight.opacity(0.6), radius: 5)
                        .position(x: w / 2, y: max(7, topH) / 2 + 2)
                }

                // Bottom glowing edge zone (Media Strip)
                if settings.bottomEnabled {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(EdgeControlTheme.accent.opacity(live.activeEdge == .bottom ? 0.65 : 0.32))
                        .frame(width: w * 0.58, height: max(7, topH))
                        .shadow(color: EdgeControlTheme.accent.opacity(0.65), radius: 5)
                        .position(x: w / 2, y: h - max(7, topH) / 2 - 2)
                }

                // 4 corner badges
                if settings.cornersEnabled {
                    cornerBadge(for: .topLeft, x: 16, y: 15)
                    cornerBadge(for: .topRight, x: w - 16, y: 15)
                    cornerBadge(for: .bottomLeft, x: 16, y: h - 15)
                    cornerBadge(for: .bottomRight, x: w - 16, y: h - 15)
                }

                // Center summary caption
                VStack(spacing: 2) {
                    Text("\(Int(round(settings.edgeWidthPercent)))% width · \(settings.activeArea.label)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                    Text("\(leftIsVolume ? "Vol ←" : "Bri ←")  ·  \(leftIsVolume ? "→ Bri" : "→ Vol")")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }

                // Active-area indicator pointer (shows live touch dot, or resting indicator on active edge)
                if let tx = live.touchX, let ty = live.touchY {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: EdgeControlTheme.accent, radius: 7)
                        .position(x: w * tx, y: h * (1.0 - ty))
                } else {
                    // Subtle resting pointer marking the active-area upper boundary
                    Circle()
                        .fill(rightColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: rightColor, radius: 4)
                        .position(x: w - max(8, sideW) / 2 - 2, y: h - activeH + 6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(height: 112)
        .onAppear { live.previewActive = true }
        .onDisappear {
            live.previewActive = false
            live.touchX = nil
            live.touchY = nil
        }
    }

    private func cornerBadge(for corner: TrackpadCorner, x: CGFloat, y: CGFloat) -> some View {
        let action = settings.action(for: corner)
        return Circle()
            .fill(EdgeControlTheme.accent.opacity(action == .doNothing ? 0.16 : 0.30))
            .frame(width: 20, height: 20)
            .overlay(
                Image(systemName: action.symbolName)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(action == .doNothing ? .secondary : EdgeControlTheme.accent)
            )
            .position(x: x, y: y)
    }
}
