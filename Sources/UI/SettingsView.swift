import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var live: LiveState
    @ObservedObject var updater: UpdateChecker

    var onBack: () -> Void
    var onOpenCorners: () -> Void
    var onRefreshPermissions: () -> Void
    var onOpenLoginSettings: (Bool) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .glassCard(cornerRadius: 999)
                }
                .buttonStyle(.plain)

                Text("Settings")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Text("v\(updater.currentVersion)")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            // Unified trackpad preview matching Home (continuous inner glow, 25% thinner sliders, corner badges)
            InteractiveTrackpadMap(settings: settings, live: live)

            ZStack(alignment: .top) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 11) {
                        // Top quick action: Configure corners
                        Button(action: onOpenCorners) {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(EdgeControlTheme.accent)
                                    .frame(width: 26, height: 26)
                                    .overlay(
                                        Image(systemName: "viewfinder")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                    )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Configure corners")
                                        .font(.system(size: 12.5, weight: .semibold))
                                    Text("4 double-tap shortcuts")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .glassCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)

                        // Top sliders group: Edge width, Sensitivity, Max touch size
                        VStack(spacing: 8) {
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
                            if settings.palmRejectionEnabled {
                                CapsuleSlider(
                                    icon: "hand.raised.fill",
                                    title: "Max touch size",
                                    valueText: String(format: "%.1f", settings.palmSizeThreshold),
                                    value: $settings.palmSizeThreshold,
                                    range: 0.8...3.5
                                )
                            }
                        }

                        sectionLabel("Edges & Palm Rejection")
                        VStack(spacing: 0) {
                            toggleRow(title: "Swap sides", subtitle: "Volume left, brightness right", isOn: $settings.swapSides)
                            divider
                            toggleRow(title: "Swap top & bottom", subtitle: "Media top, key light bottom", isOn: $settings.swapTopBottom)
                            divider
                            pickerRow(title: "Active area", subtitle: "Where a slide may start") {
                                Picker("", selection: $settings.activeAreaRaw) {
                                    ForEach(ActiveArea.allCases) { area in
                                        Text(area.label).tag(area.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 118)
                            }
                            divider
                            pickerRow(title: "Modifier guard", subtitle: "Require held key") {
                                Picker("", selection: $settings.modifierGuardRaw) {
                                    ForEach(ModifierGuard.allCases) { guardMode in
                                        Text(guardMode.label).tag(guardMode.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 118)
                            }
                            divider
                            toggleRow(title: "Ignore resting palm", subtitle: "Filters large single-touch contacts", isOn: $settings.palmRejectionEnabled)
                            divider
                            toggleRow(title: "Left edge", subtitle: settings.swapSides ? "Volume" : "Brightness", isOn: $settings.leftEnabled)
                            divider
                            toggleRow(title: "Right edge", subtitle: settings.swapSides ? "Brightness" : "Volume", isOn: $settings.rightEnabled)
                            divider
                            toggleRow(title: "Top edge", subtitle: settings.swapTopBottom ? "Media strip" : "Keyboard backlight", isOn: $settings.topEnabled)
                            divider
                            toggleRow(title: "Bottom edge", subtitle: settings.swapTopBottom ? "Keyboard backlight" : "Media strip", isOn: $settings.bottomEnabled)
                        }
                        .glassCard(cornerRadius: 14)

                        sectionLabel("While Sliding")
                        VStack(spacing: 0) {
                            toggleRow(title: "Hold the pointer", subtitle: "It stays put and hidden", isOn: $settings.holdPointer)
                            divider
                            toggleRow(title: "Precise sliding", subtitle: "Half-step precision by default", isOn: $settings.preciseSliding)
                            divider
                            toggleRow(title: "Fine control", subtitle: "Hold ⇧⌥ for quarter steps", isOn: $settings.fineControlEnabled)
                            divider
                            pickerRow(title: "Haptics", subtitle: "Rate-limited Force Touch tick") {
                                Picker("", selection: $settings.hapticStrengthRaw) {
                                    ForEach(HapticStrength.allCases) { h in
                                        Text(h.label).tag(h.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 100)
                            }
                            divider
                            toggleRow(title: "Rolling tick sound", subtitle: "Subtle iOS-style click on each step", isOn: $settings.tickSoundEnabled)
                        }
                        .glassCard(cornerRadius: 14)

                        sectionLabel("Media & HUD")
                        VStack(spacing: 0) {
                            toggleRow(title: "Slide to seek", subtitle: "Scrub media edge instead of skip", isOn: $settings.slideToSeek)
                            divider
                            toggleRow(title: "Double-tap play/pause", subtitle: "Middle of bottom edge", isOn: $settings.mediaDoubleTapMiddle)
                            divider
                            toggleRow(title: "Corner double-taps", subtitle: "Enable all 4 corner shortcuts", isOn: $settings.cornersEnabled)
                            divider
                            pickerRow(title: "HUD style", subtitle: "Level overlay") {
                                Picker("", selection: $settings.hudStyleRaw) {
                                    ForEach(HUDStyle.allCases) { style in
                                        Text(style.label).tag(style.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 118)
                            }
                            divider
                            pickerRow(title: "Appearance", subtitle: "Light or dark panel") {
                                Picker("", selection: $settings.appearanceModeRaw) {
                                    ForEach(AppearanceMode.allCases) { mode in
                                        Text(mode.label).tag(mode.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 100)
                            }
                            divider
                            pickerRow(title: "Backdrop", subtitle: "Panel background") {
                                Picker("", selection: $settings.backdropStyleRaw) {
                                    ForEach(BackdropStyle.allCases) { bg in
                                        Text(bg.label).tag(bg.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 100)
                            }
                        }
                        .glassCard(cornerRadius: 14)

                        sectionLabel("General & Software Update")
                        VStack(spacing: 0) {
                            toggleRow(title: "Show in menu bar", subtitle: "Hide icon; reopen app to configure", isOn: $settings.showMenuBarIcon)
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
                            divider
                            toggleRow(title: "Automatic updates", subtitle: "Check for new versions on launch", isOn: $settings.autoCheckUpdates)
                            divider
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Edge Control v\(updater.currentVersion)")
                                        .font(.system(size: 12, weight: .medium))
                                    updateStatusView
                                }
                                Spacer()
                                updateActionButton
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            divider
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Accessibility")
                                        .font(.system(size: 12, weight: .medium))
                                    Text(live.accessibilityGranted ? "Granted" : "Needed for pointer freeze & native HUD")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(live.accessibilityGranted ? "Open" : "Grant") {
                                    onRefreshPermissions()
                                }
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                        .glassCard(cornerRadius: 14)

                        // Developer credits footer
                        VStack(spacing: 4) {
                            Text("Made in India · Developer: Chahat")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            Link("GitHub — chahat-ji/Edge-Control", destination: URL(string: "https://github.com/chahat-ji/Edge-Control")!)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(EdgeControlTheme.accent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                }

                // Smooth fade separating the trackpad preview and scrolling menu
                SettingsTopFade()
            }
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.status {
        case .idle:
            Text("Up to date checks enabled").font(.system(size: 10)).foregroundStyle(.secondary)
        case .checking:
            Text("Checking for updates…").font(.system(size: 10)).foregroundStyle(.secondary)
        case .upToDate(let v):
            Text("You're up to date (v\(v))").font(.system(size: 10)).foregroundStyle(.green)
        case .available(let v, _, _, _, _):
            Text("Version \(v) is available").font(.system(size: 10, weight: .semibold)).foregroundStyle(EdgeControlTheme.accent)
        case .downloading(let v, let p):
            Text("Downloading \(v)… \(Int(p * 100))%").font(.system(size: 10)).foregroundStyle(.secondary)
        case .installing(let v):
            Text("Installing \(v) & relaunching…").font(.system(size: 10, weight: .semibold)).foregroundStyle(EdgeControlTheme.accent)
        case .downloaded:
            Text("Downloaded — opened in Finder").font(.system(size: 10)).foregroundStyle(.green)
        case .error(let msg):
            Text(msg).font(.system(size: 10)).foregroundStyle(.secondary)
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
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }

    private var divider: some View {
        Divider().opacity(0.25).padding(.horizontal, 12)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(AccentSwitchStyle())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func pickerRow<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct CornerPickerView: View {
    @ObservedObject var settings: AppSettings
    var onBack: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .glassCard(cornerRadius: 999)
                }
                .buttonStyle(.plain)

                Text("Corner Double-Taps")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
            }

            Text("Double-tap any trackpad corner to trigger one of 11 custom actions.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(TrackpadCorner.allCases) { corner in
                    cornerCard(corner)
                }
            }

            Spacer()
        }
    }

    private func cornerCard(_ corner: TrackpadCorner) -> some View {
        let current = settings.action(for: corner)
        return VStack(alignment: .leading, spacing: 8) {
            Text(corner.label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)

            Image(systemName: current.symbolName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(EdgeControlTheme.accent)

            Picker("", selection: Binding(
                get: { settings.action(for: corner) },
                set: { settings.setAction($0, for: corner) }
            )) {
                ForEach(CornerAction.allCases) { action in
                    Text(action.label).tag(action)
                }
            }
            .labelsHidden()
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .glassCard(cornerRadius: 16)
    }
}
