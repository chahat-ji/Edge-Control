import AppKit
import Combine
import SwiftUI

private final class AccessibilityGuideModel: ObservableObject {
    @Published var stepIndex: Int = 0
    private var timer: Timer?

    static let stepCount = 4

    init(autoPlay: Bool = true) {
        if autoPlay {
            startAutoPlay()
        }
    }

    func startAutoPlay() {
        stopAutoPlay()
        timer = Timer.scheduledTimer(withTimeInterval: 3.4, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.stepIndex = (self.stepIndex + 1) % Self.stepCount
            }
        }
    }

    func stopAutoPlay() {
        timer?.invalidate()
        timer = nil
    }

    func select(_ index: Int) {
        stopAutoPlay()
        stepIndex = (index + Self.stepCount) % Self.stepCount
    }

    func next() { select(stepIndex + 1) }
    func prev() { select(stepIndex - 1) }

    func replay() {
        stepIndex = 0
        startAutoPlay()
    }

    deinit {
        stopAutoPlay()
    }
}

/// Native macOS 27-style animated slideshow guiding users to remove (`−`) and re-add (`+`)
/// Motion Pad in Privacy & Security -> Device Control and Data Access (Accessibility).
struct AccessibilityGuideView: View {
    @StateObject private var model = AccessibilityGuideModel(autoPlay: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isInitialSetup: Bool = false
    var onOpenSettings: () -> Void
    var onOpenApp: () -> Void

    private var paneTitle: String { AppSettings.accessibilityPaneTitle }

    private let stepTitles = [
        "1. Remove the old Motion Pad entry",
        "2. Click + to open Applications",
        "3. Select Motion Pad & click Open",
        "4. Make sure the toggle is ON"
    ]

    private var stepDescriptions: [String] {
        [
            "In \(paneTitle), select Motion Pad and click the − button.",
            "Click the + button at the bottom of the list to add the updated app.",
            "Open Applications, choose Motion Pad, and click the blue Open button.",
            "Motion Pad detects permission automatically — no restart needed."
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(alignment: .top, spacing: 14) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(MotionPadTheme.accent.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(MotionPadTheme.accent.opacity(0.38), lineWidth: 0.9)
                    )
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(MotionPadTheme.accent)
                    )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center) {
                        Text(isInitialSetup ? "Enable \(paneTitle)" : "Re-enable \(paneTitle)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(isInitialSetup ? "Final Step" : "After Update")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.85))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)))
                    }
                    Text(isInitialSetup
                         ? "Grant access in Privacy & Security → \(paneTitle) for pointer freeze, custom shortcuts, and native macOS HUD."
                         : "macOS may reset permission after an update. Re-enable it in Privacy & Security → \(paneTitle) for pointer freeze, custom shortcuts, and native macOS HUD.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Simulated macOS 27 System Settings / Applications Picker Frame
            ZStack {
                if model.stepIndex == 2 {
                    applicationsPickerScene
                        .frame(width: 604, height: 272)
                } else {
                    settingsScene(step: model.stepIndex)
                        .frame(width: 604, height: 272)
                }
            }
            .frame(width: 604, height: 272)
            .clipped()
            .background(Color(red: 0.11, green: 0.114, blue: 0.133))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.9)
            )
            .shadow(color: .black.opacity(scheme == .dark ? 0.38 : 0.16), radius: 14, y: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Visual walkthrough: \(stepTitles[model.stepIndex])")
            .accessibilityValue(stepDescriptions[model.stepIndex])

            // Step caption + controls (fixed height so 1- vs 2-line captions never shift layout)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(stepTitles[model.stepIndex])
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(stepDescriptions[model.stepIndex])
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(height: 42, alignment: .leading)
                Spacer()
                HStack(spacing: 7) {
                    Button(action: { model.replay() }) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help("Replay slideshow")
                    .accessibilityLabel("Replay slideshow")

                    Button(action: { model.prev() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .accessibilityLabel("Previous step")

                    Button(action: { model.next() }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .accessibilityLabel("Next step")
                }
                .foregroundStyle(.primary)
            }

            // Progress dots
            HStack(spacing: 7) {
                Spacer()
                ForEach(0..<AccessibilityGuideModel.stepCount, id: \.self) { i in
                    Button {
                        model.select(i)
                    } label: {
                        Capsule()
                            .fill(i == model.stepIndex ? MotionPadTheme.accent : (scheme == .dark ? Color.white.opacity(0.25) : Color.black.opacity(0.18)))
                            .frame(width: i == model.stepIndex ? 22 : 7, height: 7)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(i + 1) of \(AccessibilityGuideModel.stepCount)")
                    .accessibilityAddTraits(i == model.stepIndex ? .isSelected : [])
                }
                Spacer()
            }

            Divider().opacity(0.25)

            // Footer buttons
            HStack(spacing: 10) {
                Button("Open App Anyway", action: onOpenApp)
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if !isInitialSetup {
                    Button("Done", action: onOpenApp)
                        .controlSize(.large)
                }
                Button("Open \(paneTitle) Settings", action: onOpenSettings)
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.04, green: 0.52, blue: 1.0))
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 30)
        .padding(.bottom, 26)
        .frame(width: 660, height: 560, alignment: .top)
        .background(scheme == .dark ? Color(red: 0.09, green: 0.10, blue: 0.13) : MotionPadTheme.lightCanvas)
        .onChange(of: reduceMotion) { reduced in
            if reduced { model.stopAutoPlay() }
        }
        .onDisappear {
            model.stopAutoPlay()
        }
    }

    // MARK: - Settings Window Scene (Steps 1, 2, 4)

    private func settingsScene(step: Int) -> some View {
        HStack(spacing: 0) {
            // Left generic sidebar
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 9, height: 9)
                    Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 9, height: 9)
                    Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25)).frame(width: 9, height: 9)
                }
                .padding(.bottom, 2)

                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass").font(.system(size: 9))
                    Text("Search").font(.system(size: 9.5))
                }
                .foregroundStyle(.white.opacity(0.45))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))

                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 22, height: 22)
                        .overlay(Image(systemName: "person.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.7)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Your Name").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
                        Text("Apple Account").font(.system(size: 8.5)).foregroundStyle(.white.opacity(0.45))
                    }
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    sidebarRow("wifi", "Wi-Fi", .blue, active: false)
                    sidebarRow("antenna.radiowaves.left.and.right", "Bluetooth", .indigo, active: false)
                    sidebarRow("globe", "Network", .cyan, active: false)
                    sidebarRow("battery.100", "Battery", .green, active: false)
                    sidebarRow("hand.raised.fill", "Privacy & Security", .gray, active: true)
                }
                Spacer()
            }
            .padding(11)
            .frame(width: 152)
            .background(Color(red: 0.133, green: 0.141, blue: 0.165))

            Divider().overlay(Color.white.opacity(0.08))

            // Right detail pane
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 9, weight: .semibold))
                        Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.8, height: 10)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).opacity(0.45)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.09)))

                    Text(paneTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(step + 1) / 4")
                        .font(.system(size: 9.5, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                }

                VStack(spacing: 0) {
                    Text("Apps with this access can monitor your keyboard, control any app on your Mac, and more.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)

                    Divider().overlay(Color.white.opacity(0.08))

                    appRow(name: "Sample App", isEdge: false, color: .indigo, selected: false, toggleOn: false, pulseToggle: false)
                    Divider().overlay(Color.white.opacity(0.06))

                    if step != 1 {
                        appRow(
                            name: "Motion Pad",
                            isEdge: true,
                            color: .blue,
                            selected: step == 0,
                            toggleOn: step == 3 || step == 0,
                            pulseToggle: step == 3
                        )
                        Divider().overlay(Color.white.opacity(0.06))
                    }

                    appRow(name: "Notes Helper", isEdge: false, color: .green, selected: false, toggleOn: false, pulseToggle: false)

                    if step != 3 {
                        Divider().overlay(Color.white.opacity(0.08))
                        HStack(spacing: 6) {
                            footerIcon("+", highlight: step == 1 ? MotionPadTheme.accent : nil)
                            Rectangle().fill(Color.white.opacity(0.15)).frame(width: 0.8, height: 12)
                            footerIcon("−", highlight: step == 0 ? Color(red: 1.0, green: 0.36, blue: 0.42) : nil)
                            Text(step == 0 ? "Remove old entry" : "Add updated app")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(step == 0 ? Color(red: 1.0, green: 0.62, blue: 0.66) : MotionPadTheme.accent)
                                .padding(.leading, 4)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.02))
                    }
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Spacer(minLength: 0)
            }
            .padding(15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Applications Picker Scene (Step 3)

    private var applicationsPickerScene: some View {
        let apps: [(name: String, color: Color, isEdge: Bool)] = [
            ("App Store", .blue, false),
            ("Calculator", .gray, false),
            ("Calendar", .red, false),
            ("Clock", .secondary, false),
            ("Motion Pad", .cyan, true),
            ("Mail", .blue, false),
            ("Safari", .teal, false)
        ]

        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text("FAVORITES").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white.opacity(0.35)).padding(.top, 4)
                pickerSideItem("Applications", active: true)
                pickerSideItem("Desktop", active: false)
                pickerSideItem("Documents", active: false)
                pickerSideItem("Downloads", active: false)
                Text("LOCATIONS").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white.opacity(0.35)).padding(.top, 8)
                pickerSideItem("User", active: false)
                pickerSideItem("Macintosh HD", active: false)
                Spacer()
            }
            .padding(10)
            .frame(width: 118)
            .background(Color(red: 0.133, green: 0.141, blue: 0.165))

            Divider().overlay(Color.white.opacity(0.08))

            VStack(alignment: .leading, spacing: 2) {
                Text("Applications")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                Divider().overlay(Color.white.opacity(0.08))
                ForEach(apps, id: \.name) { item in
                    HStack(spacing: 6) {
                        if item.isEdge {
                            edgeAppIcon(size: 16)
                        } else {
                            RoundedRectangle(cornerRadius: 4).fill(item.color.opacity(0.85)).frame(width: 16, height: 16)
                        }
                        Text(item.name)
                            .font(.system(size: 10, weight: item.isEdge ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(item.isEdge ? 1 : 0.82))
                        Spacer()
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(item.isEdge ? Color(red: 0.04, green: 0.52, blue: 1.0) : .clear)
                    )
                }
                Spacer()
            }
            .padding(8)
            .frame(width: 168)

            Divider().overlay(Color.white.opacity(0.08))

            VStack {
                HStack {
                    Spacer()
                    Text("3 / 4").font(.system(size: 9.5, design: .rounded)).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                edgeAppIcon(size: 62)
                    .shadow(color: MotionPadTheme.accent.opacity(0.35), radius: 12)
                Text("Motion Pad")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.top, 4)
                Text("Application")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                HStack(spacing: 6) {
                    Spacer()
                    Text("Cancel")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.10)))

                    Text("Open")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.04, green: 0.52, blue: 1.0)))
                        .overlay(
                            Group {
                                if !reduceMotion {
                                    TimelineView(.animation) { timeline in
                                        let wave = 0.5 - 0.5 * cos(timeline.date.timeIntervalSinceReferenceDate * .pi)
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(Color.white.opacity(0.2 + wave * 0.7), lineWidth: 1.5)
                                    }
                                    .allowsHitTesting(false)
                                }
                            }
                        )
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Small UI Helpers

    private func sidebarRow(_ symbol: String, _ title: String, _ color: Color, active: Bool) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4)
                .fill(color.opacity(0.85))
                .frame(width: 15, height: 15)
                .overlay(Image(systemName: symbol).font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white))
            Text(title)
                .font(.system(size: 9.5, weight: active ? .semibold : .regular))
                .foregroundStyle(.white.opacity(active ? 1 : 0.7))
            Spacer()
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3.5)
        .background(RoundedRectangle(cornerRadius: 5).fill(active ? Color.white.opacity(0.11) : .clear))
    }

    private func pickerSideItem(_ title: String, active: Bool) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: active ? .semibold : .regular))
            .foregroundStyle(.white.opacity(active ? 1 : 0.65))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(RoundedRectangle(cornerRadius: 5).fill(active ? Color.white.opacity(0.12) : .clear))
    }

    private func appRow(name: String, isEdge: Bool, color: Color, selected: Bool, toggleOn: Bool, pulseToggle: Bool) -> some View {
        HStack(spacing: 8) {
            if isEdge {
                edgeAppIcon(size: 18)
            } else {
                RoundedRectangle(cornerRadius: 4.5).fill(color.opacity(0.85)).frame(width: 18, height: 18)
            }
            Text(name)
                .font(.system(size: 10.5, weight: isEdge ? .semibold : .regular))
                .foregroundStyle(.white.opacity(isEdge ? 1 : 0.82))
            Spacer()
            Capsule()
                .fill(toggleOn ? Color(red: 0.04, green: 0.52, blue: 1.0) : Color.white.opacity(0.16))
                .frame(width: 28, height: 16)
                .overlay(alignment: toggleOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 12, height: 12).padding(2)
                }
                .overlay {
                    if pulseToggle && !reduceMotion {
                        TimelineView(.animation) { timeline in
                            let wave = 0.5 - 0.5 * cos(timeline.date.timeIntervalSinceReferenceDate * .pi)
                            Capsule()
                                .strokeBorder(MotionPadTheme.accent.opacity(wave * 0.95), lineWidth: 2)
                                .scaleEffect(1.0 + wave * 0.25)
                        }
                        .allowsHitTesting(false)
                    }
                }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(selected ? Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.22) : (pulseToggle ? Color.green.opacity(0.14) : .clear))
    }

    private func footerIcon(_ label: String, highlight: Color?) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white.opacity(highlight == nil ? 0.45 : 1))
            .frame(width: 20, height: 20)
            .background(RoundedRectangle(cornerRadius: 4).fill(highlight?.opacity(0.28) ?? .clear))
            .overlay {
                if let highlight, !reduceMotion {
                    TimelineView(.animation) { timeline in
                        let wave = 0.5 - 0.5 * cos(timeline.date.timeIntervalSinceReferenceDate * .pi)
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(highlight.opacity(0.5 + wave * 0.45), lineWidth: 1.4)
                            .scaleEffect(1.0 + wave * 0.22)
                    }
                    .allowsHitTesting(false)
                }
            }
    }

    private func edgeAppIcon(size: CGFloat) -> some View {
        Group {
            if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
               let nsImg = NSImage(contentsOf: url) {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.34), Color(white: 0.14)], startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                            .strokeBorder(MotionPadTheme.accent.opacity(0.85), lineWidth: max(0.8, size * 0.04))
                            .padding(size * 0.16)
                    )
            }
        }
        .frame(width: size, height: size)
    }
}
