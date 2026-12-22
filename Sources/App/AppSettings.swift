import Foundation
import SwiftUI

public enum TrackpadEdge: String, CaseIterable, Identifiable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }
}

public enum TrackpadCorner: String, CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .topLeft: return "Top left"
        case .topRight: return "Top right"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        }
    }
}

public enum CornerAction: String, CaseIterable, Identifiable {
    case doNothing
    case mute
    case missionControl
    case appExpose
    case showDesktop
    case launchpad
    case lockScreen
    case screenSaver
    case toggleDarkMode
    case screenshotSelection
    case playPause

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .doNothing: return "Do nothing"
        case .mute: return "Mute sound"
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show desktop"
        case .launchpad: return "Launchpad"
        case .lockScreen: return "Lock screen"
        case .screenSaver: return "Screen saver"
        case .toggleDarkMode: return "Dark mode"
        case .screenshotSelection: return "Screenshot"
        case .playPause: return "Play / Pause"
        }
    }

    public var symbolName: String {
        switch self {
        case .doNothing: return "circle.dashed"
        case .mute: return "speaker.slash"
        case .missionControl: return "squares.leading.rectangle"
        case .appExpose: return "rectangle.3.group"
        case .showDesktop: return "menubar.dock.rectangle"
        case .launchpad: return "square.grid.3x3"
        case .lockScreen: return "lock"
        case .screenSaver: return "moon.stars"
        case .toggleDarkMode: return "circle.lefthalf.filled"
        case .screenshotSelection: return "camera.viewfinder"
        case .playPause: return "playpause"
        }
    }
}

public enum HapticStrength: String, CaseIterable, Identifiable {
    case off
    case light
    case medium
    case strong

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: return "Off"
        case .light: return "Light"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }
}

public enum ActiveArea: String, CaseIterable, Identifiable {
    case whole
    case bottomThreeQuarters
    case bottomHalf
    case bottomQuarter

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .whole: return "Whole edge"
        case .bottomThreeQuarters: return "Bottom ¾"
        case .bottomHalf: return "Bottom ½"
        case .bottomQuarter: return "Bottom ¼"
        }
    }

    /// Maximum normalized Y (0 = bottom, 1 = top) where a vertical edge slide can start.
    public var maxStartY: Float {
        switch self {
        case .whole: return 1.0
        case .bottomThreeQuarters: return 0.75
        case .bottomHalf: return 0.50
        case .bottomQuarter: return 0.25
        }
    }
}

public enum ModifierGuard: String, CaseIterable, Identifiable {
    case none
    case fn
    case option
    case fnOrOption

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .none: return "None"
        case .fn: return "Fn"
        case .option: return "⌥ Option"
        case .fnOrOption: return "Fn or ⌥"
        }
    }
}

public enum HUDStyle: String, CaseIterable, Identifiable {
    case liquidGlass
    case native

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .liquidGlass: return "Liquid glass"
        case .native: return "Native macOS"
        }
    }
}

public enum AppearanceMode: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .system: return "System"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

public enum BackdropStyle: String, CaseIterable, Identifiable {
    case ribbons
    case wallpaper

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .ribbons: return "Ribbons"
        case .wallpaper: return "Wallpaper"
        }
    }
}

public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    // Master toggle
    @AppStorage("isEnabled") public var isEnabled = true

    // Edges
    @AppStorage("leftEnabled") public var leftEnabled = true
    @AppStorage("rightEnabled") public var rightEnabled = true
    @AppStorage("topEnabled") public var topEnabled = true
    @AppStorage("bottomEnabled") public var bottomEnabled = true

    @AppStorage("edgeWidthPercent") public var edgeWidthPercent = 6.0
    @AppStorage("sensitivity") public var sensitivity = 2.0
    @AppStorage("swapSides") public var swapSides = false
    @AppStorage("swapTopBottom") public var swapTopBottom = false
    @AppStorage("activeArea") public var activeAreaRaw = ActiveArea.whole.rawValue
    @AppStorage("modifierGuard") public var modifierGuardRaw = ModifierGuard.none.rawValue

    // While sliding
    @AppStorage("holdPointer") public var holdPointer = true
    @AppStorage("fineControlEnabled") public var fineControlEnabled = true
    @AppStorage("preciseSliding") public var preciseSliding = false
    @AppStorage("hapticStrength") public var hapticStrengthRaw = HapticStrength.strong.rawValue
    @AppStorage("tickSoundEnabled") public var tickSoundEnabled = true

    // Palm & touch area
    @AppStorage("palmRejectionEnabled") public var palmRejectionEnabled = true
    @AppStorage("palmSizeThreshold") public var palmSizeThreshold = 1.6

    // Media strip
    @AppStorage("slideToSeek") public var slideToSeek = false
    @AppStorage("seekSecondsPerSwipe") public var seekSecondsPerSwipe = 120.0
    @AppStorage("mediaDoubleTapMiddle") public var mediaDoubleTapMiddle = true

    // Corners
    @AppStorage("cornersEnabled") public var cornersEnabled = true
    @AppStorage("cornerTopLeft") public var cornerTopLeftRaw = CornerAction.missionControl.rawValue
    @AppStorage("cornerTopRight") public var cornerTopRightRaw = CornerAction.mute.rawValue
    @AppStorage("cornerBottomLeft") public var cornerBottomLeftRaw = CornerAction.lockScreen.rawValue
    @AppStorage("cornerBottomRight") public var cornerBottomRightRaw = CornerAction.playPause.rawValue

    // HUD & Appearance
    @AppStorage("hudStyle") public var hudStyleRaw = HUDStyle.native.rawValue
    @AppStorage("appearanceMode") public var appearanceModeRaw = AppearanceMode.dark.rawValue
    @AppStorage("backdropStyle") public var backdropStyleRaw = BackdropStyle.ribbons.rawValue

    // General & Updater
    @AppStorage("showMenuBarIcon") public var showMenuBarIcon = true
    @AppStorage("openAtLogin") public var openAtLogin = false
    @AppStorage("autoCheckUpdates") public var autoCheckUpdates = true
    @AppStorage("didSeePermissionIntro") public var didSeePermissionIntro = false

    public var activeArea: ActiveArea {
        get { ActiveArea(rawValue: activeAreaRaw) ?? .whole }
        set { activeAreaRaw = newValue.rawValue; objectWillChange.send() }
    }

    public var modifierGuard: ModifierGuard {
        get { ModifierGuard(rawValue: modifierGuardRaw) ?? .none }
        set { modifierGuardRaw = newValue.rawValue; objectWillChange.send() }
    }

    public var hapticStrength: HapticStrength {
        get { HapticStrength(rawValue: hapticStrengthRaw) ?? .medium }
        set { hapticStrengthRaw = newValue.rawValue; objectWillChange.send() }
    }

    public var hudStyle: HUDStyle {
        get { HUDStyle(rawValue: hudStyleRaw) ?? .liquidGlass }
        set { hudStyleRaw = newValue.rawValue; objectWillChange.send() }
    }

    public var appearanceMode: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceModeRaw) ?? .dark }
        set { appearanceModeRaw = newValue.rawValue; objectWillChange.send() }
    }

    public var backdropStyle: BackdropStyle {
        get { BackdropStyle(rawValue: backdropStyleRaw) ?? .ribbons }
        set { backdropStyleRaw = newValue.rawValue; objectWillChange.send() }
    }

    public func action(for corner: TrackpadCorner) -> CornerAction {
        let raw: String
        switch corner {
        case .topLeft: raw = cornerTopLeftRaw
        case .topRight: raw = cornerTopRightRaw
        case .bottomLeft: raw = cornerBottomLeftRaw
        case .bottomRight: raw = cornerBottomRightRaw
        }
        return CornerAction(rawValue: raw) ?? .doNothing
    }

    public func setAction(_ action: CornerAction, for corner: TrackpadCorner) {
        switch corner {
        case .topLeft: cornerTopLeftRaw = action.rawValue
        case .topRight: cornerTopRightRaw = action.rawValue
        case .bottomLeft: cornerBottomLeftRaw = action.rawValue
        case .bottomRight: cornerBottomRightRaw = action.rawValue
        }
        objectWillChange.send()
    }

    public func cycleHaptics() {
        let all = HapticStrength.allCases
        let idx = all.firstIndex(of: hapticStrength) ?? 0
        hapticStrength = all[(idx + 1) % all.count]
    }

    public init() {}
}

public enum PanelRoute {
    case main
    case settings
    case corners
}

public final class LiveState: ObservableObject {
    public static let shared = LiveState()

    @Published public var panelRoute: PanelRoute = .main

    @Published public var accessibilityGranted = false
    @Published public var volumeLevel: Double = 0.5
    @Published public var isMuted = false
    @Published public var brightnessLevel: Double = 0.6
    @Published public var keyLightLevel: Double = 0.4
    @Published public var keyLightAvailable = true
    @Published public var activeEdge: TrackpadEdge?
    @Published public var activeStatusText = "Slide an edge"
    @Published public var connectedTrackpadCount = 0

    public init() {}
}
