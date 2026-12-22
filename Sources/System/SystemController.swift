import AppKit
import AudioToolbox
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.hidsystem

/// Unified hardware control, media keys, haptics, and 11 corner shortcut actions.
public final class SystemController {
    public static let shared = SystemController()

    private typealias DSGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias SACLockScreenImmediateFn = @convention(c) () -> Int32
    private typealias CoreDockSendNotificationFn = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Int32
    private typealias MRMediaRemoteSendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias MRMediaRemoteGetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping (CFDictionary?) -> Void) -> Void
    private typealias MRMediaRemoteSetElapsedTimeFn = @convention(c) (Double) -> Void

    // MediaRemote command IDs (MRCommand)
    private static let kMRTogglePlayPause: UInt32 = 2
    private static let kMRNextTrack: UInt32 = 4
    private static let kMRPreviousTrack: UInt32 = 5
    private static let kMRSkipForward: UInt32 = 17
    private static let kMRSkipBackward: UInt32 = 18

    private var dsGetBrightness: DSGetBrightnessFn?
    private var dsSetBrightness: DSSetBrightnessFn?
    private var sacLockScreen: SACLockScreenImmediateFn?
    private var coreDockSendNotification: CoreDockSendNotificationFn?
    private var mrSendCommand: MRMediaRemoteSendCommandFn?
    private var mrGetNowPlayingInfo: MRMediaRemoteGetNowPlayingInfoFn?
    private var mrSetElapsedTime: MRMediaRemoteSetElapsedTimeFn?
    private var kbClient: NSObject?
    private var cachedBrightness: Double = 0.6
    private var cachedKeyLight: Double = 0.4
    private var hidConnect: io_connect_t = 0
    private var brightnessTarget: Double = 0.6
    private var brightnessRampToken: UInt64 = 0
    private let brightnessQueue = DispatchQueue(label: "com.local.edgecontrol.brightness", qos: .userInteractive)
    private let seekQueue = DispatchQueue(label: "com.local.edgecontrol.seek", qos: .userInteractive)
    private let seekLock = NSLock()
    private var seekProcess: Process?
    private var seekStdin: FileHandle?
    private lazy var tickSoundData: Data = Self.generateTickWAV()

    private init() {
        loadDisplayServices()
        loadKeyboardBrightness()
        loadPrivateSystemHelpers()
        openHIDSystem()
    }

    deinit {
        stopSeekHelper()
        if hidConnect != 0 {
            IOServiceClose(hidConnect)
        }
    }

    private func openHIDSystem() {
        let matching = IOServiceMatching(kIOHIDSystemClass)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        if IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &conn) == KERN_SUCCESS {
            hidConnect = conn
        }
    }

    // MARK: - Dynamic Private Framework Loaders

    private func loadDisplayServices() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let h = dlopen(path, RTLD_LAZY) else { return }
        if let g = dlsym(h, "DisplayServicesGetBrightness") {
            dsGetBrightness = unsafeBitCast(g, to: DSGetBrightnessFn.self)
        }
        if let s = dlsym(h, "DisplayServicesSetBrightness") {
            dsSetBrightness = unsafeBitCast(s, to: DSSetBrightnessFn.self)
        }
    }

    private func loadKeyboardBrightness() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard dlopen(path, RTLD_LAZY) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return
        }
        kbClient = cls.init()
    }

    private func loadPrivateSystemHelpers() {
        if let loginHandle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
           let sym = dlsym(loginHandle, "SACLockScreenImmediate") {
            sacLockScreen = unsafeBitCast(sym, to: SACLockScreenImmediateFn.self)
        }
        if let asHandle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY),
           let sym = dlsym(asHandle, "CoreDockSendNotification") {
            coreDockSendNotification = unsafeBitCast(sym, to: CoreDockSendNotificationFn.self)
        }
        if let mrHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) {
            if let sym = dlsym(mrHandle, "MRMediaRemoteSendCommand") {
                mrSendCommand = unsafeBitCast(sym, to: MRMediaRemoteSendCommandFn.self)
            }
            if let sym = dlsym(mrHandle, "MRMediaRemoteGetNowPlayingInfo") {
                mrGetNowPlayingInfo = unsafeBitCast(sym, to: MRMediaRemoteGetNowPlayingInfoFn.self)
            }
            if let sym = dlsym(mrHandle, "MRMediaRemoteSetElapsedTime") {
                mrSetElapsedTime = unsafeBitCast(sym, to: MRMediaRemoteSetElapsedTimeFn.self)
            }
        }
    }

    // MARK: - Volume (CoreAudio + NX_KEYTYPE)

    private func defaultOutputDevice() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        return deviceID
    }

    public func readVolume() -> Double {
        let device = defaultOutputDevice()
        guard device != kAudioObjectUnknown else { return 0.5 }
        var volume: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr {
            return Double(max(0, min(1, volume)))
        }
        return 0.5
    }

    public func readMuted() -> Bool {
        let device = defaultOutputDevice()
        guard device != kAudioObjectUnknown else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr {
            return muted != 0
        }
        return false
    }

    @discardableResult
    public func adjustVolume(by delta: Double, postMediaKey: Bool) -> Double {
        let next = max(0, min(1, readVolume() + delta))
        setVolume(next)
        if postMediaKey {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN
            postSystemKey(key)
        }
        return next
    }

    public func setVolume(_ value: Double) {
        let device = defaultOutputDevice()
        guard device != kAudioObjectUnknown else { return }
        var vol = Float32(max(0, min(1, value)))
        let size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(device, &address, 0, nil, size, &vol)
        if vol > 0.001 && readMuted() {
            setMuted(false)
        }
    }

    public func setMuted(_ muted: Bool) {
        let device = defaultOutputDevice()
        guard device != kAudioObjectUnknown else { return }
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(device, &address, 0, nil, size, &val)
    }

    public func toggleMute() {
        setMuted(!readMuted())
    }

    // MARK: - Display Brightness

    public func readBrightness() -> Double {
        var value: Float = Float(cachedBrightness)
        if let get = dsGetBrightness, get(CGMainDisplayID(), &value) == 0 {
            cachedBrightness = Double(max(0, min(1, value)))
        }
        return cachedBrightness
    }

    @discardableResult
    public func adjustBrightness(by delta: Double, postMediaKey: Bool) -> Double {
        let base = dsSetBrightness != nil ? brightnessTarget : readBrightness()
        let next = max(0, min(1, base + delta))
        if dsSetBrightness != nil {
            let start = cachedBrightness
            brightnessTarget = next
            smoothRampBrightness(from: start, to: next)
        } else {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_BRIGHTNESS_UP : NX_KEYTYPE_BRIGHTNESS_DOWN
            postSystemKey(key)
            cachedBrightness = next
            brightnessTarget = next
        }
        if postMediaKey && dsSetBrightness != nil {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_BRIGHTNESS_UP : NX_KEYTYPE_BRIGHTNESS_DOWN
            postSystemKey(key)
        }
        return next
    }

    /// Smoothly eases DisplayServices luminance in the background (~110 ms, 11 micro-steps)
    /// so brightness transitions glide smoothly even when sliding in discrete steps.
    private func smoothRampBrightness(from start: Double, to target: Double) {
        guard let set = dsSetBrightness else { return }
        brightnessRampToken &+= 1
        let token = brightnessRampToken
        let steps = 11
        let duration: TimeInterval = 0.11

        cachedBrightness = target
        brightnessQueue.async { [weak self] in
            for i in 1...steps {
                guard let self, self.brightnessRampToken == token else { return }
                let t = Double(i) / Double(steps)
                let eased = 1.0 - pow(1.0 - t, 2.2) // smooth ease-out
                let value = start + (target - start) * eased
                _ = set(CGMainDisplayID(), Float(max(0, min(1, value))))
                if i < steps {
                    Thread.sleep(forTimeInterval: duration / Double(steps))
                }
            }
        }
    }

    // MARK: - Keyboard Backlight

    public func readKeyLight() -> Double? {
        guard let kbClient else { return nil }
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        guard kbClient.responds(to: sel),
              let imp = kbClient.method(for: sel) else {
            return cachedKeyLight
        }
        typealias Fn = @convention(c) (AnyObject, Selector, UInt64) -> Float
        let fn = unsafeBitCast(imp, to: Fn.self)
        let val = fn(kbClient, sel, 1)
        cachedKeyLight = Double(max(0, min(1, val)))
        return cachedKeyLight
    }

    @discardableResult
    public func adjustKeyLight(by delta: Double, postMediaKey: Bool) -> Double {
        if postMediaKey {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_ILLUMINATION_UP : NX_KEYTYPE_ILLUMINATION_DOWN
            postSystemKey(key)
            cachedKeyLight = max(0, min(1, (readKeyLight() ?? cachedKeyLight) + delta))
            return cachedKeyLight
        }
        let current = readKeyLight() ?? cachedKeyLight
        let next = max(0, min(1, current + delta))
        if let kbClient {
            let sel = NSSelectorFromString("setBrightness:forKeyboard:")
            if kbClient.responds(to: sel), let imp = kbClient.method(for: sel) {
                typealias Fn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
                let fn = unsafeBitCast(imp, to: Fn.self)
                _ = fn(kbClient, sel, Float(next), 1)
                cachedKeyLight = next
                return next
            }
        }
        let key: Int32 = delta >= 0 ? NX_KEYTYPE_ILLUMINATION_UP : NX_KEYTYPE_ILLUMINATION_DOWN
        postSystemKey(key)
        cachedKeyLight = next
        return next
    }

    // MARK: - Media Controls (MediaRemote primary + NX_KEYTYPE / Arrow fallback)

    @discardableResult
    private func sendMediaRemoteCommand(_ command: UInt32, options: [String: Any]? = nil) -> Bool {
        guard let mrSendCommand else { return false }
        return mrSendCommand(command, options as CFDictionary?)
    }

    public func playPause() {
        if sendMediaRemoteCommand(Self.kMRTogglePlayPause) {
            return
        }
        postSystemKey(NX_KEYTYPE_PLAY)
    }

    public func skipTrack(forward: Bool) {
        if sendMediaRemoteCommand(forward ? Self.kMRNextTrack : Self.kMRPreviousTrack) {
            return
        }
        postSystemKey(forward ? NX_KEYTYPE_NEXT : NX_KEYTYPE_PREVIOUS)
    }

    /// Continuously scrubs the active media session using the persistent Apple-signed
    /// `seek_helper.swift` daemon (zero cold-start lag, zero snapbacks).
    public func seekMedia(deltaSeconds: Double) {
        guard deltaSeconds != 0 else { return }
        let line = String(format: "SEEK %.3f\n", deltaSeconds)
        sendSeekHelperLine(line)
    }

    public func endSeek() {
        sendSeekHelperLine("END\n")
    }

    public func stopSeekHelper() {
        seekLock.lock()
        let proc = seekProcess
        let stdin = seekStdin
        seekProcess = nil
        seekStdin = nil
        seekLock.unlock()

        if let stdin {
            try? stdin.write(contentsOf: Data("QUIT\n".utf8))
            try? stdin.close()
        }
        proc?.terminate()
    }

    private func sendSeekHelperLine(_ line: String) {
        seekQueue.async { [weak self] in
            guard let self else { return }
            self.ensureSeekHelperRunning()
            self.seekLock.lock()
            let stdin = self.seekStdin
            self.seekLock.unlock()
            guard let stdin, let data = line.data(using: .utf8) else { return }
            do {
                try stdin.write(contentsOf: data)
            } catch {
                self.stopSeekHelper()
            }
        }
    }

    private func ensureSeekHelperRunning() {
        seekLock.lock()
        if let proc = seekProcess, proc.isRunning, seekStdin != nil {
            seekLock.unlock()
            return
        }
        seekLock.unlock()

        guard let helperPath = Bundle.main.path(forResource: "seek_helper", ofType: "swift") else {
            return
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
        proc.arguments = [helperPath]
        let inPipe = Pipe()
        let outPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        proc.terminationHandler = { [weak self] terminated in
            guard let self else { return }
            self.seekLock.lock()
            if self.seekProcess === terminated {
                self.seekProcess = nil
                self.seekStdin = nil
            }
            self.seekLock.unlock()
        }

        do {
            try proc.run()
        } catch {
            return
        }

        seekLock.lock()
        seekProcess = proc
        seekStdin = inPipe.fileHandleForWriting
        seekLock.unlock()

        // Drain stdout asynchronously so the pipe buffer never fills and blocks the helper.
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            _ = handle.availableData
        }
    }

    // MARK: - Haptics & iOS-Style Rolling Tick Sound

    public func performHaptic(_ strength: HapticStrength) {
        guard strength != .off else { return }

        // Single clean hardware Force Touch pulse per rate-limited tick (no overlap)
        let actuationID: Int32
        switch strength {
        case .off: return
        case .light: actuationID = 1
        case .medium: actuationID = 3
        case .strong: actuationID = 6
        }

        if MultitouchBridge.fireHaptic(actuationID: actuationID) {
            return
        }

        // Fallback: AppKit performer on main thread
        DispatchQueue.main.async {
            let performer = NSHapticFeedbackManager.defaultPerformer
            switch strength {
            case .off: break
            case .light: performer.perform(.alignment, performanceTime: .now)
            case .medium: performer.perform(.generic, performanceTime: .now)
            case .strong: performer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    /// Distinct soft boundary thud played once when Volume, Brightness, or Key Light reaches 0% or 100%.
    public func performLimitHaptic() {
        if MultitouchBridge.fireHaptic(actuationID: 15) {
            return
        }
        DispatchQueue.main.async {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    /// Plays a tiny synthesized 6 ms percussive click (zero bundled assets) modeled after iOS picker ticks.
    public func playTickSound(strength: HapticStrength) {
        let vol: Float
        switch strength {
        case .off: vol = 0.14
        case .light: vol = 0.12
        case .medium: vol = 0.18
        case .strong: vol = 0.24
        }
        DispatchQueue.main.async { [tickSoundData] in
            if let s = NSSound(data: tickSoundData) {
                s.volume = vol
                s.play()
            }
        }
    }

    /// Synthesizes a 6 ms 16-bit mono PCM WAV click in memory once (~570 bytes).
    private static func generateTickWAV() -> Data {
        let sampleRate = 44100
        let sampleCount = 264 // ~6 ms
        var samples = [Int16](repeating: 0, count: sampleCount)
        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleRate)
            let env = exp(-t * 950.0)
            let wave = sin(2.0 * .pi * 1650.0 * t) * 0.65 + sin(2.0 * .pi * 3100.0 * t) * 0.35
            samples[i] = Int16(max(-1.0, min(1.0, wave * env)) * 18000.0)
        }

        let dataSize = UInt32(sampleCount * 2)
        var wav = Data()
        wav.append(contentsOf: "RIFF".utf8)
        var chunkSize = 36 + dataSize
        wav.append(Data(bytes: &chunkSize, count: 4))
        wav.append(contentsOf: "WAVEfmt ".utf8)
        var subchunk1: UInt32 = 16
        var audioFormat: UInt16 = 1
        var numChannels: UInt16 = 1
        var sr = UInt32(sampleRate)
        var byteRate = UInt32(sampleRate * 2)
        var blockAlign: UInt16 = 2
        var bitsPerSample: UInt16 = 16
        wav.append(Data(bytes: &subchunk1, count: 4))
        wav.append(Data(bytes: &audioFormat, count: 2))
        wav.append(Data(bytes: &numChannels, count: 2))
        wav.append(Data(bytes: &sr, count: 4))
        wav.append(Data(bytes: &byteRate, count: 4))
        wav.append(Data(bytes: &blockAlign, count: 2))
        wav.append(Data(bytes: &bitsPerSample, count: 2))
        wav.append(contentsOf: "data".utf8)
        var dSize = dataSize
        wav.append(Data(bytes: &dSize, count: 4))
        samples.withUnsafeBufferPointer { ptr in
            wav.append(Data(buffer: ptr))
        }
        return wav
    }

    // MARK: - 11 Corner Actions

    public func executeCornerAction(_ action: CornerAction) {
        switch action {
        case .doNothing:
            break
        case .mute:
            toggleMute()
        case .missionControl:
            if !sendCoreDockNotification("com.apple.expose.awake") {
                launchTool("/usr/bin/open", ["-a", "Mission Control"])
            }
        case .appExpose:
            if !sendCoreDockNotification("com.apple.expose.front.awake") {
                postKeyCombo(keyCode: 125, flags: [.maskControl]) // Ctrl + Down Arrow
            }
        case .showDesktop:
            if !sendCoreDockNotification("com.apple.showdesktop.awake") {
                postKeyCombo(keyCode: 103, flags: []) // F11
            }
        case .launchpad:
            let launchpadPath = "/System/Applications/Launchpad.app"
            let appsPath = "/System/Applications/Apps.app"
            if FileManager.default.fileExists(atPath: launchpadPath) {
                launchTool("/usr/bin/open", [launchpadPath])
            } else if FileManager.default.fileExists(atPath: appsPath) {
                launchTool("/usr/bin/open", [appsPath])
            } else {
                _ = sendCoreDockNotification("com.apple.launchpad.toggle")
            }
        case .lockScreen:
            lockScreen()
        case .screenSaver:
            let saverPath = "/System/Library/CoreServices/ScreenSaverEngine.app"
            if FileManager.default.fileExists(atPath: saverPath) {
                launchTool("/usr/bin/open", [saverPath])
            } else {
                launchTool("/usr/bin/open", ["-a", "ScreenSaverEngine"])
            }
        case .toggleDarkMode:
            launchTool("/usr/bin/osascript", ["-e", "tell app \"System Events\" to tell appearance preferences to set dark mode to not dark mode"])
        case .screenshotSelection:
            launchTool("/usr/sbin/screencapture", ["-ic"])
        case .playPause:
            playPause()
        }
    }

    private func lockScreen() {
        if let sacLockScreen, sacLockScreen() == 0 {
            return
        }
        postKeyCombo(keyCode: 12, flags: [.maskControl, .maskCommand]) // Fallback: Ctrl + Cmd + Q
    }

    @discardableResult
    private func sendCoreDockNotification(_ name: String) -> Bool {
        guard let coreDockSendNotification else { return false }
        return coreDockSendNotification(name as CFString, nil) == 0
    }

    // MARK: - Event Posting Helpers (IOHIDPostEvent + CGEvent fallback)

    private func postSystemKey(_ key: Int32) {
        if postHIDSystemKey(key) {
            return
        }
        func send(down: Bool) {
            let state: Int32 = down ? 0xa00 : 0xb00
            let data1 = (key << 16) | state
            let flags = NSEvent.ModifierFlags(rawValue: UInt(state))
            guard let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: Int(data1),
                data2: -1
            ) else { return }
            ev.cgEvent?.post(tap: .cghidEventTap)
        }
        send(down: true)
        send(down: false)
    }

    private func postHIDSystemKey(_ key: Int32) -> Bool {
        guard hidConnect != 0 else { return false }
        func send(down: Bool) -> kern_return_t {
            var event = NXEventData()
            event.compound.subType = Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS)
            event.compound.misc.L.0 = (key << 16) | (down ? 0xa00 : 0xb00)
            let loc = IOGPoint(x: 0, y: 0)
            return IOHIDPostEvent(hidConnect, UInt32(NX_SYSDEFINED), loc, &event, UInt32(kNXEventDataVersion), 0, 0)
        }
        return send(down: true) == KERN_SUCCESS && send(down: false) == KERN_SUCCESS
    }

    private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func launchTool(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }
}
