import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarPanelView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @ObservedObject var updater: UpdateChecker

    var isWindow: Bool = false
    var onRefreshPermissions: () -> Void
    var onRefreshLevels: () -> Void
    var onOpenLoginSettings: (Bool) -> Void
    var onShowAccessibilityGuide: () -> Void = {}
    var onShowSetupGuide: () -> Void = {}
    var onOpenSettingsWindow: (SettingsTab?, TrackpadCorner?) -> Void = { _, _ in }
    var onOpenControlWindow: () -> Void = {}
    var onRefreshTrackpads: () -> Void = {}

    var body: some View {
        let maxH = max(460, min(680, (NSScreen.main?.visibleFrame.height ?? 800) - 32))
        let paddedContent = mainContent
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
            .padding(.top, isWindow ? 30 : 14)
            .frame(width: 348)

        ViewThatFits(in: .vertical) {
            paddedContent
            ScrollView(.vertical, showsIndicators: true) {
                paddedContent
            }
            .frame(width: 348, height: maxH)
        }
        .frame(width: 348)
        .frame(maxHeight: maxH)
        .background(
            Group {
                if settings.backdropStyle == .ribbons {
                    RibbonsBackdrop(isPopover: !isWindow)
                } else {
                    WallpaperBackdrop(material: isWindow ? .hudWindow : .popover)
                }
            }
        )
        .onAppear {
            onRefreshLevels()
        }
    }

    private var mainContent: some View {
        VStack(spacing: 10) {
            header
            updateNotificationBanner
            if live.connectedTrackpadCount == 0 {
                noTrackpadBanner
            }
            if !live.accessibilityGranted && (!settings.didSeePermissionIntro || live.showPostUpdateAccessibilityBanner) {
                permissionIntroCard
            }
            if let undo = settings.lastPresetUndo {
                presetUndoBanner(presetTitle: undo.presetTitle)
            }

            Group {
                InteractiveTrackpadMap(
                    settings: settings,
                    live: live,
                    showEdgeGlow: false,
                    showPalmCircle: false,
                    onSelectCorner: { corner in
                        onOpenSettingsWindow(.corners, corner)
                    },
                    onOpenEdgeSettings: { _ in
                        onOpenSettingsWindow(.edges, nil)
                    },
                    onAdjustVolume: { newVal in
                        SystemController.shared.setVolume(newVal)
                        live.volumeLevel = newVal
                        live.isMuted = newVal <= 0.001
                    },
                    onAdjustBrightness: { newVal in
                        let delta = newVal - live.brightnessLevel
                        live.brightnessLevel = SystemController.shared.adjustBrightness(by: delta, postMediaKey: false)
                    },
                    onAdjustKeyLight: { newVal in
                        let current = SystemController.shared.readKeyLight() ?? live.keyLightLevel
                        let delta = newVal - current
                        live.keyLightLevel = SystemController.shared.adjustKeyLight(by: delta, postMediaKey: false)
                    },
                    onMediaPrev: { SystemController.shared.skipTrack(forward: false) },
                    onMediaPlayPause: { SystemController.shared.playPause() },
                    onMediaNext: { SystemController.shared.skipTrack(forward: true) },
                    onDropCornerItem: { corner, provider in
                        handleDrop(provider: provider, onto: corner)
                    }
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Presets")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        if settings.isCustomPreset {
                            Text("Custom")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(MotionPadTheme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(MotionPadTheme.accent.opacity(0.14)))
                        }
                        Spacer()
                        Button("Corners…") {
                            onOpenSettingsWindow(.corners, nil)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(MotionPadTheme.accent)
                    }
                    presetTileGrid
                }

                VStack(spacing: 8) {
                    CapsuleSlider(
                        icon: "waveform.path.ecg",
                        title: "Sensitivity",
                        valueText: String(format: "%.1f×", settings.sensitivity),
                        value: $settings.sensitivity,
                        range: 0.5...4.0
                    )
                    let mediaEdgeEnabled = settings.swapTopBottom ? settings.topEnabled : settings.bottomEnabled
                    if settings.slideToSeek && mediaEdgeEnabled {
                        CapsuleSlider(
                            icon: "arrow.left.and.right",
                            title: "Seek range",
                            valueText: "\(Int(round(settings.seekSecondsPerSwipe)))s",
                            value: $settings.seekSecondsPerSwipe,
                            range: 20...1000
                        )
                    }
                }
            }
            .opacity(settings.isEnabled ? 1.0 : 0.45)
            .allowsHitTesting(settings.isEnabled)
            .animation(.easeInOut(duration: 0.16), value: settings.isEnabled)

            footer
        }
    }

    private func handleDrop(provider: NSItemProvider, onto corner: TrackpadCorner) {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url else { return }
                DispatchQueue.main.async {
                    if url.pathExtension.lowercased() == "app" {
                        settings.setAction(.openApp, for: corner)
                        settings.setCustomAppPath(url.path, for: corner)
                        settings.markCustomized()
                    } else {
                        settings.setAction(.openURL, for: corner)
                        settings.setCustomURL(url.absoluteString, for: corner)
                        settings.markCustomized()
                    }
                }
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url else { return }
                DispatchQueue.main.async {
                    settings.setAction(.openURL, for: corner)
                    settings.setCustomURL(url.absoluteString, for: corner)
                    settings.markCustomized()
                }
            }
        }
    }

    private var noTrackpadBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.slash")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text("No Apple Trackpad Detected")
                    .font(.system(size: 11.5, weight: .semibold))
                Text("Connect a Magic Trackpad or use a MacBook trackpad.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Refresh") {
                onRefreshTrackpads()
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .glassCard(cornerRadius: 12)
    }

    private func presetUndoBanner(presetTitle: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(MotionPadTheme.accent)
            Text("Applied \(presetTitle)")
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            Spacer()
            Button("Undo") {
                withAnimation(.easeInOut(duration: 0.16)) {
                    settings.undoLastPresetChange()
                }
                SystemController.shared.performHaptic(settings.hapticStrength)
            }
            .controlSize(.small)
            .keyboardShortcut("z", modifiers: .command)

            Button {
                withAnimation(.easeOut(duration: 0.15)) {
                    settings.lastPresetUndo = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss undo notification")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCard(cornerRadius: 12)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    @ViewBuilder
    private var updateNotificationBanner: some View {
        switch updater.status {
        case .available(let version, let zipURL, let dmgURL, let sha256, let pageURL):
            if updater.dismissedVersion != version {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MotionPadTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Update Available (\(version))")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Click Update to install & relaunch.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button("Later") {
                        withAnimation(.easeOut(duration: 0.15)) {
                            updater.dismissedVersion = version
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    Button("Update") {
                        Task {
                            await updater.downloadAndInstall(
                                version: version,
                                zipURL: zipURL,
                                dmgURL: dmgURL,
                                expectedSHA256: sha256,
                                fallbackPageURL: pageURL
                            )
                        }
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .tint(MotionPadTheme.accent)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .glassCard(cornerRadius: 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        case .downloading(let version, let progress):
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Downloading \(version)… \(Int(progress * 100))%")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                    Spacer()
                }
                ProgressView(value: progress, total: 1.0)
                    .tint(MotionPadTheme.accent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .glassCard(cornerRadius: 12)
        case .installing(let version):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Installing \(version) & relaunching…")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MotionPadTheme.accent)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .glassCard(cornerRadius: 12)
        case .downloaded:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.green)
                Text("Update downloaded — opened in Finder.")
                    .font(.system(size: 10.5, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .glassCard(cornerRadius: 12)
        default:
            EmptyView()
        }
    }

    private var permissionIntroCard: some View {
        let isPostUpdate = live.showPostUpdateAccessibilityBanner
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.shield.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(MotionPadTheme.accent)
                Text(isPostUpdate ? "Re-enable \(AppSettings.accessibilityPaneTitle)" : "Optional \(AppSettings.accessibilityPaneTitle)")
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer()
            }
            Text(isPostUpdate
                 ? "macOS may reset access after updates. Grant for pointer freeze, shortcuts & native HUD."
                 : "Volume & brightness work now. Grant for pointer freeze, shortcuts & native HUD.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Grant Access") {
                    settings.didSeePermissionIntro = true
                    live.showPostUpdateAccessibilityBanner = false
                    onRefreshPermissions()
                }
                .controlSize(.small)
                Button("Guide") {
                    settings.didSeePermissionIntro = true
                    live.showPostUpdateAccessibilityBanner = false
                    onShowAccessibilityGuide()
                }
                .controlSize(.small)
                Button("Later") {
                    withAnimation(.easeOut(duration: 0.15)) {
                        settings.didSeePermissionIntro = true
                        live.showPostUpdateAccessibilityBanner = false
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 14)
    }

    private var header: some View {
        HStack(spacing: 8) {
            MotionPadAppIconView(size: 22)
                .opacity(settings.isEnabled ? 1.0 : 0.55)
            Text("Motion Pad")
                .font(.system(size: 15, weight: .bold))
            Spacer()

            HStack(spacing: 5) {
                Circle()
                    .fill(live.connectedTrackpadCount == 0 ? Color.orange : (settings.isEnabled ? Color.green : Color.gray))
                    .frame(width: 7, height: 7)
                Text(live.connectedTrackpadCount == 0 ? "No Trackpad" : (settings.isEnabled ? "Ready" : "Paused"))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .glassCard(cornerRadius: 999)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Motion Pad status")
            .accessibilityValue(live.connectedTrackpadCount == 0 ? "No trackpad detected" : (settings.isEnabled ? "Ready" : "Paused"))

            Toggle(isOn: $settings.isEnabled) {
                Text("Enable Motion Pad")
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(MotionPadTheme.accent)
            .help(settings.isEnabled ? "Pause Motion Pad (⌘P)" : "Resume Motion Pad (⌘P)")
        }
    }

    private var presetTileGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(EdgePreset.allCases) { preset in
                let isSelected = !settings.isCustomPreset && settings.selectedPreset == preset
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        settings.applyPreset(preset)
                    }
                    SystemController.shared.performHaptic(settings.hapticStrength)
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(isSelected ? preset.accentColor : Color.gray.opacity(0.32))
                            .frame(width: 26, height: 26)
                            .overlay(
                                Image(systemName: preset.symbolName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(preset.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(preset.subtitle)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .glassCard(cornerRadius: 14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? preset.accentColor.opacity(0.85) : Color.clear, lineWidth: 1.4)
                    )
                }
                .buttonStyle(.plain)
                .help(preset.detail)
                .accessibilityLabel("\(preset.title) preset")
                .accessibilityValue(isSelected ? "Selected" : preset.subtitle)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                onOpenSettingsWindow(nil, nil)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Settings…")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .glassCard(cornerRadius: 999)
            }
            .buttonStyle(.plain)
            .help("Open Settings (⌘,)")

            if !isWindow {
                Button {
                    onOpenControlWindow()
                } label: {
                    Image(systemName: "macwindow")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .glassCard(cornerRadius: 999)
                }
                .buttonStyle(.plain)
                .help("Open Control Window")
                .accessibilityLabel("Open Control Window")
            }

            Spacer()

            Button {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Quit")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .glassCard(cornerRadius: 999)
            }
            .buttonStyle(.plain)
            .help("Quit Motion Pad (⌘Q)")
        }
    }
}
