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
        VStack(spacing: 10) {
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

            // Live trackpad map: reflects edge width, active area, corners, swap sides, and live touch pointer
            InteractiveTrackpadMap(settings: settings, live: live)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 11) {
                    sectionLabel("Edges & Touch Area")
                    VStack(spacing: 0) {
                        VStack(spacing: 6) {
                            CapsuleSlider(
                                icon: "arrow.left.and.right.to.line",
                                title: "Edge width",
                                valueText: "\(Int(round(settings.edgeWidthPercent)))%",
                                value: $settings.edgeWidthPercent,
                                range: 2...15
                            )
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        divider
                        toggleRow(title: "Swap sides", subtitle: "Volume left, brightness right", isOn: $settings.swapSides)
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
                        toggleRow(title: "Left edge", subtitle: settings.swapSides ? "Volume" : "Brightness", isOn: $settings.leftEnabled)
                        divider
                        toggleRow(title: "Right edge", subtitle: settings.swapSides ? "Brightness" : "Volume", isOn: $settings.rightEnabled)
                        divider
                        toggleRow(title: "Top edge", subtitle: "Keyboard backlight", isOn: $settings.topEnabled)
                        divider
                        toggleRow(title: "Bottom edge", subtitle: "Media strip", isOn: $settings.bottomEnabled)
                    }
                    .glassCard(cornerRadius: 14)

                    sectionLabel("Palm Rejection")
                    VStack(spacing: 0) {
                        toggleRow(title: "Ignore resting palm", subtitle: "Filters large single-touch contacts", isOn: $settings.palmRejectionEnabled)
                        if settings.palmRejectionEnabled {
                            divider
                            CapsuleSlider(
                                icon: "hand.raised.fill",
                                title: "Max touch size",
                                valueText: String(format: "%.1f", settings.palmSizeThreshold),
                                value: $settings.palmSizeThreshold,
                                range: 0.8...3.5
                            )
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                        }
                    }
                    .glassCard(cornerRadius: 14)

                    sectionLabel("While Sliding")
                    VStack(spacing: 0) {
                        toggleRow(title: "Hold the pointer", subtitle: "It stays put and hidden", isOn: $settings.holdPointer)
                        divider
                        toggleRow(title: "Precise sliding", subtitle: "Quarter steps by default", isOn: $settings.preciseSliding)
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

                    sectionLabel("Media & Corners")
                    VStack(spacing: 0) {
                        toggleRow(title: "Slide to seek", subtitle: "Scrub bottom edge instead of skip", isOn: $settings.slideToSeek)
                        divider
                        toggleRow(title: "Double-tap play/pause", subtitle: "Middle of bottom edge", isOn: $settings.mediaDoubleTapMiddle)
                        divider
                        toggleRow(title: "Corner double-taps", subtitle: "4 configurable shortcuts", isOn: $settings.cornersEnabled)
                        divider
                        Button(action: onOpenCorners) {
                            HStack {
                                Text("Configure corners")
                                    .font(.system(size: 12, weight: .medium))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                    }
                    .glassCard(cornerRadius: 14)

                    sectionLabel("HUD & Appearance")
                    VStack(spacing: 0) {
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

                    sectionLabel("General & Updates")
                    VStack(spacing: 0) {
                        toggleRow(title: "Show in menu bar", subtitle: "Hide icon; reopen app to configure", isOn: $settings.showMenuBarIcon)
                        divider
                        toggleRow(
                            title: "Open at login",
                            subtitle: "Launch silently in menu bar",
                            isOn: Binding(
                                get: { settings.openAtLogin },
                                set: { val in
                                    settings.openAtLogin = val
                                    onOpenLoginSettings(val)
                                }
                            )
                        )
                        divider
                        toggleRow(title: "Auto-check updates", subtitle: "Check GitHub on launch", isOn: $settings.autoCheckUpdates)
                        divider
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("owner/repo", text: $settings.updateRepoSlug)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11))
                            HStack {
                                updateStatusView
                                Spacer()
                                Button("Check now") {
                                    Task {
                                        await updater.checkForUpdates(repoSlug: settings.updateRepoSlug, silent: false)
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        divider
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Accessibility")
                                    .font(.system(size: 12, weight: .medium))
                                Text(live.accessibilityGranted ? "Granted" : "Required for pointer lock & keys")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(live.accessibilityGranted ? "Recheck" : "Grant") {
                                onRefreshPermissions()
                            }
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                    }
                    .glassCard(cornerRadius: 14)
                }
                .padding(.bottom, 6)
            }
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.status {
        case .idle:
            Text("Ready to check").font(.system(size: 10)).foregroundStyle(.secondary)
        case .checking:
            Text("Checking…").font(.system(size: 10)).foregroundStyle(.secondary)
        case .upToDate(let v):
            Text("Up to date (v\(v))").font(.system(size: 10)).foregroundStyle(.green)
        case .available(let v, let url):
            Button("Download \(v)") { updater.openRelease(url) }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(EdgeControlTheme.accent)
                .buttonStyle(.plain)
        case .error(let msg):
            Text(msg).font(.system(size: 10)).foregroundStyle(.orange)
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
