import AppKit
import SwiftUI
import UniformTypeIdentifiers

private final class SettingsWindowUIState: ObservableObject {
    @Published var showResetConfirm = false
}

/// Single unified Settings panel divided 6:4:
/// - Left (60%, fixed): Big hero trackpad preview + 4 presets + 4 sliders.
/// - Right (40%, scrollable): Corner settings first, then cleanly grouped Edge, Feel, HUD, General, and Update controls.
struct SettingsWindowView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @ObservedObject var updater: UpdateChecker

    var onRefreshPermissions: () -> Void
    var onOpenLoginSettings: (Bool) -> Void
    var onShowAccessibilityGuide: () -> Void
    var onShowSetupGuide: () -> Void
    var onRefreshTrackpads: () -> Void

    @StateObject private var uiState = SettingsWindowUIState()

    var body: some View {
        GeometryReader { geo in
            let totalW = max(840, geo.size.width)
            let leftW = floor(totalW * 0.60)
            let rightW = max(320, totalW - leftW - 1)

            HStack(spacing: 0) {
                // LEFT 60% — FIXED (no scroll)
                leftPane
                    .frame(width: leftW)
                    .frame(maxHeight: .infinity, alignment: .top)

                Divider()
                    .opacity(0.28)

                // RIGHT 40% — SCROLLABLE (starts with Corner settings)
                rightPane
                    .frame(width: rightW)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(minWidth: 860, minHeight: 590)
        .background(
            Group {
                if settings.backdropStyle == .ribbons {
                    RibbonsBackdrop(isPopover: false)
                } else {
                    WallpaperBackdrop(material: .underWindowBackground)
                }
            }
        )
        .preferredColorScheme(settings.appearanceMode.colorScheme)
        .alert("Reset All Settings?", isPresented: $uiState.showResetConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Reset to Defaults", role: .destructive) {
                settings.resetToDefaults()
            }
        } message: {
            Text("This restores edge widths, sensitivity, HUD options, and all 4 corner shortcuts to the Binge Watcher defaults.")
        }
    }

    // MARK: - Left Fixed Pane (60%): Big Trackpad + 4 Presets + 4 Sliders

    private var leftPane: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Top bar: Title + status pill + master toggle
            HStack(spacing: 10) {
                MotionPadAppIconView(size: 24)
                    .opacity(settings.isEnabled ? 1.0 : 0.55)

                Text("Motion Pad")
                    .font(.system(size: 17, weight: .bold))

                HStack(spacing: 5) {
                    Circle()
                        .fill(live.connectedTrackpadCount == 0 ? Color.orange : (settings.isEnabled ? Color.green : Color.gray))
                        .frame(width: 7, height: 7)
                    Text(live.connectedTrackpadCount == 0 ? "No Trackpad" : (settings.isEnabled ? "Ready" : "Paused"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .glassCard(cornerRadius: 999)

                Spacer()

                if let undo = settings.lastPresetUndo {
                    HStack(spacing: 6) {
                        Text("Applied \(undo.presetTitle)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Button("Undo") {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                settings.undoLastPresetChange()
                            }
                            SystemController.shared.performHaptic(settings.hapticStrength)
                        }
                        .controlSize(.small)
                        .keyboardShortcut("z", modifiers: .command)
                    }
                }

                Toggle("", isOn: $settings.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(MotionPadTheme.accent)
                    .help(settings.isEnabled ? "Pause Motion Pad (⌘P)" : "Resume Motion Pad (⌘P)")
            }

            // BIG interactive hero trackpad preview — scales smoothly to fill left pane without overflowing
            InteractiveTrackpadMap(
                settings: settings,
                live: live,
                showEdgeGlow: true,
                showPalmCircle: true,
                large: true,
                onSelectCorner: { corner in
                    live.focusedCorner = corner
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
                    let cur = SystemController.shared.readKeyLight() ?? live.keyLightLevel
                    live.keyLightLevel = SystemController.shared.adjustKeyLight(by: newVal - cur, postMediaKey: false)
                },
                onMediaPrev: { SystemController.shared.skipTrack(forward: false) },
                onMediaPlayPause: { SystemController.shared.playPause() },
                onMediaNext: { SystemController.shared.skipTrack(forward: true) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(settings.isEnabled ? 1.0 : 0.48)
            .animation(.easeInOut(duration: 0.16), value: settings.isEnabled)

            // 4 Presets (2x2 grid)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("Presets")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if settings.isCustomPreset {
                        Text("Custom")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(MotionPadTheme.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(MotionPadTheme.accent.opacity(0.14)))
                    }
                    Spacer()
                    Text("Drag edges to test · Click corners to jump")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 2)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 9) {
                    ForEach(EdgePreset.allCases) { preset in
                        let isSelected = !settings.isCustomPreset && settings.selectedPreset == preset
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                settings.applyPreset(preset)
                            }
                            SystemController.shared.performHaptic(settings.hapticStrength)
                        } label: {
                            HStack(spacing: 9) {
                                Circle()
                                    .fill(isSelected ? preset.accentColor : Color.gray.opacity(0.32))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Image(systemName: preset.symbolName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                    )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(preset.subtitle)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .glassCard(cornerRadius: 13)
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(isSelected ? preset.accentColor.opacity(0.88) : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(preset.detail)
                    }
                }
            }

            // 4 Sliders (2x2 grid)
            VStack(alignment: .leading, spacing: 6) {
                Text("Tuning")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                    CapsuleSlider(
                        icon: "arrow.left.and.right.to.line",
                        title: "Edge width",
                        valueText: "\(Int(round(settings.edgeWidthPercent)))%",
                        value: $settings.edgeWidthPercent,
                        range: 2...15
                    )
                    CapsuleSlider(
                        icon: "waveform.path.ecg",
                        title: "Sensitivity",
                        valueText: String(format: "%.1f×", settings.sensitivity),
                        value: $settings.sensitivity,
                        range: 0.5...4.0
                    )
                    CapsuleSlider(
                        icon: "arrow.left.and.right",
                        title: "Seek range",
                        valueText: "\(Int(round(settings.seekSecondsPerSwipe)))s",
                        value: $settings.seekSecondsPerSwipe,
                        range: 20...1000
                    )
                    CapsuleSlider(
                        icon: "hand.raised.fill",
                        title: "Max touch size",
                        valueText: String(format: "%.1f", settings.palmSizeThreshold),
                        value: $settings.palmSizeThreshold,
                        range: 0.8...3.5
                    )
                    .opacity(settings.palmRejectionEnabled ? 1.0 : 0.45)
                    .allowsHitTesting(settings.palmRejectionEnabled)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Right Scrollable Pane (40%): Corners first, then grouped settings

    private var rightPane: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Corner Double-Taps
                    cornersSection

                    // 2. Edges & Palm Rejection
                    edgesSection

                    // 3. Feel & Haptics
                    feelSection

                    // 4. HUD & Appearance
                    appearanceSection

                    // 5. General & Hardware
                    generalSection

                    // 6. Software Update & Reset
                    updatesAndResetSection

                    // Credits footer
                    VStack(spacing: 3) {
                        Text("Made in India · Developer: Chahat")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Link("GitHub — chahat-ji/motionpad", destination: URL(string: "https://github.com/chahat-ji/motionpad")!)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MotionPadTheme.accent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .padding(16)
            }
            .onChange(of: live.focusedCorner) { corner in
                guard let corner else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(corner.id, anchor: .center)
                }
            }
        }
    }

    // MARK: - Sections

    private var cornersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Corner Double-Taps")
            VStack(spacing: 0) {
                toggleRow(
                    title: "Enable corner double-taps",
                    subtitle: "Double-tap any corner for quick actions",
                    isOn: customizedBinding(\.cornersEnabled)
                )
            }
            .glassCard(cornerRadius: 13)

            VStack(spacing: 8) {
                ForEach(TrackpadCorner.allCases) { corner in
                    CornerConfigCard(
                        settings: settings,
                        live: live,
                        corner: corner,
                        isFocused: live.focusedCorner == corner,
                        onGrantAccessibility: onRefreshPermissions
                    )
                    .id(corner.id)
                }
            }
            .opacity(settings.cornersEnabled ? 1.0 : 0.45)
            .allowsHitTesting(settings.cornersEnabled)
        }
    }

    private var edgesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Edges & Palm Rejection")
            VStack(spacing: 0) {
                toggleRow(
                    title: "Swap left & right sides",
                    subtitle: "Volume left, brightness right",
                    isOn: customizedBinding(\.swapSides)
                )
                divider
                toggleRow(
                    title: "Swap top & bottom edges",
                    subtitle: "Media strip top, key light bottom",
                    isOn: customizedBinding(\.swapTopBottom)
                )
                divider
                pickerRow(title: "Swipe strictness", subtitle: settings.swipeStrictness.subtitle) {
                    Picker("", selection: customizedRawBinding(\.swipeStrictnessRaw)) {
                        ForEach(SwipeStrictness.allCases) { level in
                            Text(level.label).tag(level.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 112)
                }
                divider
                pickerRow(title: "Active area", subtitle: "Start zone on left & right edges") {
                    Picker("", selection: $settings.activeAreaRaw) {
                        ForEach(ActiveArea.allCases) { area in
                            Text(area.label).tag(area.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 112)
                }
                divider
                pickerRow(title: "Modifier guard", subtitle: "Require held key") {
                    Picker("", selection: $settings.modifierGuardRaw) {
                        ForEach(ModifierGuard.allCases) { guardMode in
                            Text(guardMode.label).tag(guardMode.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 112)
                }
                divider
                toggleRow(
                    title: "Ignore resting palm",
                    subtitle: "Filters contacts wider than Max touch size",
                    isOn: $settings.palmRejectionEnabled
                )
            }
            .glassCard(cornerRadius: 13)

            // Compact 2x2 grid for individual edge toggles
            VStack(spacing: 0) {
                toggleRow(title: "Left edge", subtitle: settings.swapSides ? "Volume" : "Brightness", isOn: customizedBinding(\.leftEnabled))
                divider
                toggleRow(title: "Right edge", subtitle: settings.swapSides ? "Brightness" : "Volume", isOn: customizedBinding(\.rightEnabled))
                divider
                toggleRow(title: "Top edge", subtitle: settings.swapTopBottom ? "Media strip" : "Keyboard backlight", isOn: customizedBinding(\.topEnabled))
                divider
                toggleRow(title: "Bottom edge", subtitle: settings.swapTopBottom ? "Keyboard backlight" : "Media strip", isOn: customizedBinding(\.bottomEnabled))
            }
            .glassCard(cornerRadius: 13)
        }
    }

    private var feelSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Feel & Haptics")
            VStack(spacing: 0) {
                toggleRow(
                    title: "Hold the pointer",
                    subtitle: "Keep cursor still & hidden while sliding",
                    isOn: $settings.holdPointer
                )
                divider
                toggleRow(
                    title: "Precise sliding",
                    subtitle: "Half-step (0.5×) resolution by default",
                    isOn: $settings.preciseSliding
                )
                divider
                toggleRow(
                    title: "Fine control",
                    subtitle: "Hold ⇧⌥ for quarter-step (0.25×)",
                    isOn: $settings.fineControlEnabled
                )
                divider
                pickerRow(title: "Haptics", subtitle: "Equal Force Touch tick on all edges") {
                    Picker("", selection: Binding(
                        get: { settings.hapticStrengthRaw },
                        set: { raw in
                            settings.hapticStrengthRaw = raw
                            settings.objectWillChange.send()
                            SystemController.shared.performHaptic(settings.hapticStrength)
                        }
                    )) {
                        ForEach(HapticStrength.allCases) { h in
                            Text(h.label).tag(h.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
                divider
                toggleRow(
                    title: "Rolling tick sound",
                    subtitle: "Subtle click on each detent",
                    isOn: $settings.tickSoundEnabled
                )
            }
            .glassCard(cornerRadius: 13)
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("HUD & Appearance")
            VStack(spacing: 0) {
                pickerRow(title: "HUD style", subtitle: "On-screen level overlay") {
                    Picker("", selection: $settings.hudStyleRaw) {
                        ForEach(HUDStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 118)
                }
                if settings.hudStyle == .native && !live.accessibilityGranted {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.orange)
                            .font(.system(size: 11))
                        Text("Using Liquid glass until \(AppSettings.accessibilityPaneTitle) is granted.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Grant") { onRefreshPermissions() }
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
                divider
                pickerRow(title: "Appearance", subtitle: "Light, dark, or match macOS") {
                    Picker("", selection: $settings.appearanceModeRaw) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
                divider
                pickerRow(title: "Backdrop", subtitle: "Panel background style") {
                    Picker("", selection: $settings.backdropStyleRaw) {
                        ForEach(BackdropStyle.allCases) { bg in
                            Text(bg.label).tag(bg.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
            }
            .glassCard(cornerRadius: 13)
        }
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("General & System")
            VStack(spacing: 0) {
                toggleRow(
                    title: "Show in menu bar",
                    subtitle: "Hiding keeps Control Window available",
                    isOn: $settings.showMenuBarIcon
                )
                divider
                toggleRow(
                    title: "Open at login",
                    subtitle: "Launch silently in background",
                    isOn: Binding(
                        get: { settings.openAtLogin },
                        set: { val in
                            settings.openAtLogin = val
                            onOpenLoginSettings(val)
                        }
                    )
                )
                if let warn = live.loginItemWarning {
                    Text(warn)
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }
                divider
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(AppSettings.accessibilityPaneTitle)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            statusBadge(
                                text: live.accessibilityGranted ? "Granted" : "Optional",
                                color: live.accessibilityGranted ? .green : .orange
                            )
                        }
                        Text("Pointer freeze, shortcuts & native HUD")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Guide") { onShowAccessibilityGuide() }
                        .controlSize(.small)
                    Button(live.accessibilityGranted ? "Open" : "Grant") {
                        onRefreshPermissions()
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                divider
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text("Trackpad")
                                .font(.system(size: 12, weight: .medium))
                            statusBadge(
                                text: live.connectedTrackpadCount > 0 ? "\(live.connectedTrackpadCount) OK" : "None",
                                color: live.connectedTrackpadCount > 0 ? .green : .orange
                            )
                        }
                        Text(live.keyLightAvailable ? "Keyboard backlight available" : "No backlit keyboard detected")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Refresh") { onRefreshTrackpads() }
                        .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                divider
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Setup Guide")
                            .font(.system(size: 12, weight: .medium))
                        Text("Interactive walkthrough & presets")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Replay") { onShowSetupGuide() }
                        .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .glassCard(cornerRadius: 13)
        }
    }

    private var updatesAndResetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Updates & Reset")
            VStack(spacing: 0) {
                toggleRow(
                    title: "Automatic updates",
                    subtitle: "Check GitHub Releases on launch",
                    isOn: $settings.autoCheckUpdates
                )
                divider
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Motion Pad v\(updater.currentVersion)")
                            .font(.system(size: 12, weight: .medium))
                        updateStatusView
                    }
                    Spacer()
                    updateActionButton
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                divider
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Reset Settings")
                            .font(.system(size: 12, weight: .medium))
                        Text("Restore default zones & shortcuts")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reset…", role: .destructive) {
                        uiState.showResetConfirm = true
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .glassCard(cornerRadius: 13)
        }
    }

    // MARK: - Helpers

    private func customizedBinding(_ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { val in
                settings[keyPath: keyPath] = val
                settings.markCustomized()
            }
        )
    }

    private func customizedRawBinding(_ keyPath: ReferenceWritableKeyPath<AppSettings, String>) -> Binding<String> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { val in
                settings[keyPath: keyPath] = val
                settings.markCustomized()
            }
        )
    }

    private func statusBadge(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(color.opacity(0.15)))
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.status {
        case .idle:
            Text("Ready to check for updates").font(.system(size: 10)).foregroundStyle(.secondary)
        case .checking:
            Text("Checking for updates…").font(.system(size: 10)).foregroundStyle(.secondary)
        case .upToDate(let v):
            Text("Up to date (v\(v))").font(.system(size: 10)).foregroundStyle(.green)
        case .available(let v, _, _, _, _):
            Text("Version \(v) is available").font(.system(size: 10, weight: .semibold)).foregroundStyle(MotionPadTheme.accent)
        case .downloading(let v, let p):
            Text("Downloading \(v)… \(Int(p * 100))%").font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
        case .installing(let v):
            Text("Installing \(v) & relaunching…").font(.system(size: 10, weight: .semibold)).foregroundStyle(MotionPadTheme.accent)
        case .downloaded:
            Text("Downloaded — opened in Finder").font(.system(size: 10)).foregroundStyle(.green)
        case .error(let msg):
            Text(msg).font(.system(size: 10)).foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private var updateActionButton: some View {
        switch updater.status {
        case .available(let version, let zipURL, let dmgURL, let sha256, let pageURL):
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
            .buttonStyle(.borderedProminent)
            .tint(MotionPadTheme.accent)
            .controlSize(.small)
        case .checking, .downloading, .installing:
            ProgressView()
                .controlSize(.small)
        default:
            Button("Check") {
                Task { await updater.checkForUpdates(silent: false) }
            }
            .controlSize(.small)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }

    private var divider: some View {
        Divider().opacity(0.25).padding(.horizontal, 12)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(AccentSwitchStyle())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func pickerRow<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Corner Config Card (Drag & Drop + 1-Stroke Shortcut Recorder + Sheet App Picker + URL Validation)

private final class CornerCardDropState: ObservableObject {
    @Published var isDropTargeted = false
}

private struct CornerConfigCard: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    let corner: TrackpadCorner
    let isFocused: Bool
    var onGrantAccessibility: () -> Void

    @StateObject private var dropState = CornerCardDropState()

    var body: some View {
        let current = settings.action(for: corner)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: current.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MotionPadTheme.accent)
                    .frame(width: 20)

                Text(corner.label)
                    .font(.system(size: 12, weight: .semibold))

                Spacer()

                Picker("", selection: Binding(
                    get: { settings.action(for: corner) },
                    set: {
                        settings.setAction($0, for: corner)
                        settings.markCustomized()
                    }
                )) {
                    ForEach(CornerAction.allCases) { action in
                        Text(action.label).tag(action)
                    }
                }
                .labelsHidden()
                .frame(width: 132)
            }

            switch current {
            case .customShortcut:
                ShortcutRecorderRow(
                    settings: settings,
                    live: live,
                    corner: corner,
                    onGrantAccessibility: onGrantAccessibility
                )

            case .openApp:
                AppPickerRow(
                    appPath: settings.customAppPath(for: corner),
                    onPick: { chooseApp(for: corner) },
                    onClear: {
                        settings.setCustomAppPath(nil, for: corner)
                        settings.markCustomized()
                    }
                )

            case .openURL:
                URLCornerRow(settings: settings, corner: corner)

            default:
                EmptyView()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 13)
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    dropState.isDropTargeted ? MotionPadTheme.volumeTop : (isFocused ? MotionPadTheme.accent : Color.clear),
                    lineWidth: dropState.isDropTargeted || isFocused ? 1.6 : 0
                )
        )
        .onDrop(of: [.fileURL, .url], isTargeted: $dropState.isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            loadDrop(provider: provider)
            return true
        }
    }

    private func loadDrop(provider: NSItemProvider) {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                guard let url else { return }
                DispatchQueue.main.async {
                    if url.pathExtension.lowercased() == "app" {
                        settings.setAction(.openApp, for: corner)
                        settings.setCustomAppPath(url.path, for: corner)
                    } else {
                        settings.setAction(.openURL, for: corner)
                        settings.setCustomURL(url.absoluteString, for: corner)
                    }
                    settings.markCustomized()
                }
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                let url = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                guard let url else { return }
                DispatchQueue.main.async {
                    settings.setAction(.openURL, for: corner)
                    settings.setCustomURL(url.absoluteString, for: corner)
                    settings.markCustomized()
                }
            }
        }
    }

    private func chooseApp(for corner: TrackpadCorner) {
        let panel = NSOpenPanel()
        panel.title = "Choose Application"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        if let hostWindow = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: hostWindow) { response in
                if response == .OK, let url = panel.url {
                    settings.setCustomAppPath(url.path, for: corner)
                    settings.markCustomized()
                }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            settings.setCustomAppPath(url.path, for: corner)
            settings.markCustomized()
        }
    }
}

private struct URLCornerRow: View {
    @ObservedObject var settings: AppSettings
    let corner: TrackpadCorner

    var body: some View {
        let raw = settings.customURL(for: corner)
        let valid = AppSettings.isValidURLInput(raw)
        let isEmpty = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: valid ? "checkmark.circle.fill" : (isEmpty ? "globe" : "exclamationmark.triangle.fill"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(valid ? Color.green : (isEmpty ? Color.secondary : Color.orange))

                TextField(
                    "https://claude.ai or shortcuts://…",
                    text: Binding(
                        get: { settings.customURL(for: corner) },
                        set: {
                            settings.setCustomURL($0, for: corner)
                            settings.markCustomized()
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

                if let url = AppSettings.normalizeURLString(raw), valid {
                    Button("Test") {
                        NSWorkspace.shared.open(url)
                    }
                    .controlSize(.small)
                }
            }

            if !isEmpty && !valid {
                Text("Enter a valid domain or scheme (e.g. github.com)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.orange)
            }
        }
    }
}

private final class SingleStrokeRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var statusNote: String?
    @Published var manualMods: NSEvent.ModifierFlags = []
    private var keyMonitor: Any?

    func start(onCapture: @escaping (CustomShortcut) -> Void) {
        stop()
        isRecording = true
        LiveState.shared.isRecordingShortcut = true
        statusNote = nil

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let mods = event.modifierFlags.intersection([.control, .option, .shift, .command])

            if event.keyCode == 53 && mods.isEmpty {
                self.stop()
                return nil
            }

            let fallbackChar = event.charactersIgnoringModifiers
            if let shortcut = CustomShortcut.from(keyCode: event.keyCode, modifierFlags: mods, fallbackSymbol: fallbackChar) {
                onCapture(shortcut)
                self.stop()
                return nil
            } else {
                self.statusNote = "Unsupported key — try another or use Pick…"
                return nil
            }
        }
    }

    func stop() {
        isRecording = false
        LiveState.shared.isRecordingShortcut = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    deinit {
        stop()
    }
}

private struct ShortcutRecorderRow: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    let corner: TrackpadCorner
    var onGrantAccessibility: () -> Void

    @StateObject private var recorder = SingleStrokeRecorder()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let saved = settings.customShortcut(for: corner)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button {
                    if recorder.isRecording {
                        recorder.stop()
                    } else {
                        recorder.start { shortcut in
                            settings.setCustomShortcut(shortcut, for: corner)
                            settings.markCustomized()
                        }
                    }
                } label: {
                    recordButtonLabel(saved: saved)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Record shortcut for \(corner.label)")
                .accessibilityValue(saved?.displayString ?? "Not set")

                Menu {
                    Text("Manual Pick (for reserved combos)")
                    Divider()
                    Menu("Toggle Modifiers") {
                        modifierMenuButton("⌃ Control", flag: .control)
                        modifierMenuButton("⌥ Option", flag: .option)
                        modifierMenuButton("⇧ Shift", flag: .shift)
                        modifierMenuButton("⌘ Command", flag: .command)
                    }
                    Divider()
                    ForEach(ShortcutKeyToken.mainKeys) { token in
                        Button(token.label) {
                            guard let code = token.keyCode else { return }
                            if let sc = CustomShortcut.from(keyCode: code, modifierFlags: recorder.manualMods, fallbackSymbol: token.symbol) {
                                settings.setCustomShortcut(sc, for: corner)
                                settings.markCustomized()
                            }
                        }
                    }
                } label: {
                    Text("Pick…")
                        .font(.system(size: 10.5))
                }
                .controlSize(.small)
                .frame(width: 58)

                if saved != nil {
                    Button {
                        recorder.stop()
                        settings.setCustomShortcut(nil, for: corner)
                        settings.markCustomized()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear shortcut")
                    .accessibilityLabel("Clear shortcut")
                }
            }

            if let note = recorder.statusNote {
                Text(note)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.orange)
            } else if !live.accessibilityGranted {
                HStack(spacing: 4) {
                    Text("Needs \(AppSettings.accessibilityPaneTitle) to send keys.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.orange)
                    Button("Grant") { onGrantAccessibility() }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(MotionPadTheme.accent)
                }
            }
        }
        .onDisappear {
            recorder.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if recorder.isRecording {
                recorder.stop()
            }
        }
    }

    private func recordButtonLabel(saved: CustomShortcut?) -> some View {
        let recording: Bool = recorder.isRecording
        let iconName: String = recording ? "record.circle" : "keyboard"
        let iconColor: Color = recording ? .red : MotionPadTheme.accent
        let titleText: String = recording ? "Press shortcut… (Esc cancels)" : (saved?.displayString ?? "Click to Record")
        let titleWeight: Font.Weight = (saved != nil || recording) ? .semibold : .medium
        let textColor: Color = recording ? .red : .primary
        let bgFill: Color = recording
            ? Color.red.opacity(0.12)
            : (scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
        let strokeCol: Color = recording
            ? Color.red.opacity(0.65)
            : (scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12))

        return HStack(spacing: 6) {
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(iconColor)
            Text(titleText)
                .font(.system(size: 11, weight: titleWeight, design: .rounded))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(bgFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(strokeCol, lineWidth: 0.9)
        )
    }

    private func modifierMenuButton(_ title: String, flag: NSEvent.ModifierFlags) -> some View {
        let active = recorder.manualMods.contains(flag)
        return Button(active ? "✓ \(title)" : title) {
            if active {
                recorder.manualMods.remove(flag)
            } else {
                recorder.manualMods.insert(flag)
            }
        }
    }
}

private struct AppPickerRow: View {
    let appPath: String?
    var onPick: () -> Void
    var onClear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let path = appPath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .frame(width: 18, height: 18)
                Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text("No app selected")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            Spacer()

            Button("Choose…", action: onPick)
                .controlSize(.small)

            if appPath != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear app")
                .accessibilityLabel("Clear selected app")
            }
        }
    }
}
