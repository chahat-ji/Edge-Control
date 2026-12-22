import AppKit
import SwiftUI

public enum HUDKind {
    case volume
    case brightness
    case keyLight
    case media
}

private final class HUDModel: ObservableObject {
    @Published var title = "Volume"
    @Published var symbol = "speaker.wave.2.fill"
    @Published var value: Double = 0.5
    @Published var kind: HUDKind = .volume
    @Published var isVertical = true
    @Published var bounceDirection: CGFloat = 0 // +1 = stretch up (100%), -1 = stretch down (0%)
}

/// Single reusable click-through floating NSPanel for the liquid-glass edge HUD.
/// Uses sleek vertical bars for Volume & Brightness and horizontal pills for Key Light & Media.
public final class EdgeHUDController {
    private var panel: NSPanel?
    private let model = HUDModel()
    private var hideWorkItem: DispatchWorkItem?

    public init() {}

    public func show(edge: TrackpadEdge, title: String, symbol: String, value: Double, kind: HUDKind) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let vertical = (kind == .volume || kind == .brightness)
            self.model.title = title
            self.model.symbol = symbol
            self.model.value = max(0, min(1, value))
            self.model.kind = kind
            self.model.isVertical = vertical
            if vertical && (value >= 0.999 || value <= 0.001) {
                let dir: CGFloat = value >= 0.999 ? 1.0 : -1.0
                withAnimation(.spring(response: 0.16, dampingFraction: 0.55)) {
                    self.model.bounceDirection = dir
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.46)) {
                        self?.model.bounceDirection = 0
                    }
                }
            }

            let targetSize = vertical ? NSSize(width: 58, height: 196) : NSSize(width: 210, height: 62)
            let panel = self.ensurePanel(size: targetSize)
            if panel.frame.size != targetSize {
                panel.setContentSize(targetSize)
            }
            self.position(panel: panel, for: edge)

            if !panel.isVisible {
                panel.alphaValue = 0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.14
                    panel.animator().alphaValue = 1
                }
            }

            self.hideWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self, weak panel] in
                guard let panel else { return }
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.25
                    panel.animator().alphaValue = 0
                }, completionHandler: {
                    panel.orderOut(nil)
                    self?.hideWorkItem = nil
                })
            }
            self.hideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05, execute: item)
        }
    }

    private func ensurePanel(size: NSSize) -> NSPanel {
        if let panel { return panel }

        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.contentView = NSHostingView(rootView: EdgeHUDView(model: model))
        panel = p
        return p
    }

    private func position(panel: NSPanel, for edge: TrackpadEdge) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        let pad: CGFloat = 24

        let origin: CGPoint
        switch edge {
        case .left:
            origin = CGPoint(x: frame.minX + pad, y: frame.midY - size.height / 2)
        case .right:
            origin = CGPoint(x: frame.maxX - size.width - pad, y: frame.midY - size.height / 2)
        case .top:
            origin = CGPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height - pad)
        case .bottom:
            origin = CGPoint(x: frame.midX - size.width / 2, y: frame.minY + pad)
        }
        panel.setFrameOrigin(origin)
    }
}

private struct EdgeHUDView: View {
    @ObservedObject var model: HUDModel

    private var topColor: Color {
        switch model.kind {
        case .volume: return EdgeControlTheme.volumeTop
        case .brightness: return EdgeControlTheme.brightnessTop
        case .keyLight: return EdgeControlTheme.keyLight
        case .media: return EdgeControlTheme.accent
        }
    }

    private var bottomColor: Color {
        switch model.kind {
        case .volume: return EdgeControlTheme.volumeBottom
        case .brightness: return EdgeControlTheme.brightnessBottom
        case .keyLight: return EdgeControlTheme.accent
        case .media: return EdgeControlTheme.accent
        }
    }

    var body: some View {
        Group {
            if model.isVertical {
                VStack(spacing: 10) {
                    Text("\(Int(round(model.value * 100)))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    GeometryReader { geo in
                        let h = max(1, geo.size.height)
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [topColor, bottomColor],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: max(10, h * model.value))
                                .overlay(alignment: .top) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.92))
                                        .frame(width: 10, height: 2.5)
                                        .padding(.top, 4)
                                }
                        }
                    }
                    .frame(width: 18)

                    Image(systemName: model.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(topColor)
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 12)
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: model.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(topColor)
                        Text(model.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        if model.kind != .media {
                            Text("\(Int(round(model.value * 100)))%")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }

                    if model.kind != .media {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.16))
                                Capsule()
                                    .fill(topColor)
                                    .frame(width: max(8, geo.size.width * model.value))
                            }
                        }
                        .frame(height: 6)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: model.isVertical ? 26 : 18, style: .continuous)
                .fill(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: model.isVertical ? 26 : 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.9)
        )
        .scaleEffect(
            x: model.bounceDirection == 0 ? 1.0 : 0.93,
            y: model.bounceDirection == 0 ? 1.0 : 1.09,
            anchor: model.bounceDirection >= 0 ? .bottom : .top
        )
    }
}
