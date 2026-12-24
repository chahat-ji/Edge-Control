import AppKit
import AudioToolbox
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.hidsystem

public struct NowPlayingSnapshot {
    public var title: String
    public var artist: String
    public var duration: Double
    public var elapsed: Double
    public var isPlaying: Bool
    public var artwork: NSImage?

    public init(title: String = "", artist: String = "", duration: Double = 0, elapsed: Double = 0, isPlaying: Bool = false, artwork: NSImage? = nil) {
        self.title = title
        self.artist = artist
        self.duration = duration
        self.elapsed = elapsed
        self.isPlaying = isPlaying
        self.artwork = artwork
    }
}

/// Unified hardware control, media keys, haptics, and corner shortcut actions.
public final class SystemController {
    public static let shared = SystemController()

    private typealias DSGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias SACLockScreenImmediateFn = @convention(c) () -> Int32
    private typealias CoreDockSendNotificationFn = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Int32
    private typealias MRMediaRemoteSendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias MRMediaRemoteGetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping (CFDictionary?) -> Void) -> Void
    private typealias MRMediaRemoteGetNowPlayingIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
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
    private var mrGetIsPlaying: MRMediaRemoteGetNowPlayingIsPlayingFn?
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
    private var seekStdoutBuffer = Data()
    private var pendingToggleCompletion: ((NowPlayingSnapshot) -> Void)?
    private var toggleGeneration: UInt64 = 0
    private var _latestNowPlaying = NowPlayingSnapshot()
    public var latestNowPlaying: NowPlayingSnapshot {
        seekLock.lock()
        defer { seekLock.unlock() }
        return _latestNowPlaying
    }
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
            if let sym = dlsym(mrHandle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
                mrGetIsPlaying = unsafeBitCast(sym, to: MRMediaRemoteGetNowPlayingIsPlayingFn.self)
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

    public func defaultOutputDeviceName() -> String {
        let device = defaultOutputDevice()
        guard device != kAudioObjectUnknown else { return "Volume" }
        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = withUnsafeMutablePointer(to: &name) { ptr in
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, ptr)
        }
        if status == noErr {
            let s = (name as String).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { return s }
        }
        return "Volume"
    }

    @discardableResult
    public func adjustVolume(by delta: Double, postMediaKey: Bool, quarterStep: Bool = false) -> Double {
        let next = max(0, min(1, readVolume() + delta))
        if postMediaKey {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN
            postSystemKey(key, quarterStep: quarterStep)
        } else {
            setVolume(next)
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

    public func toggleMute(postMediaKey: Bool = false) {
        if postMediaKey {
            postSystemKey(NX_KEYTYPE_MUTE)
            return
        }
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
    public func adjustBrightness(by delta: Double, postMediaKey: Bool, quarterStep: Bool = false) -> Double {
        let base = dsSetBrightness != nil ? brightnessTarget : readBrightness()
        let next = max(0, min(1, base + delta))
        if postMediaKey {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_BRIGHTNESS_UP : NX_KEYTYPE_BRIGHTNESS_DOWN
            postSystemKey(key, quarterStep: quarterStep)
            cachedBrightness = next
            brightnessTarget = next
            return next
        }
        if dsSetBrightness != nil {
            let start = cachedBrightness
            brightnessTarget = next
            smoothRampBrightness(from: start, to: next)
        } else {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_BRIGHTNESS_UP : NX_KEYTYPE_BRIGHTNESS_DOWN
            postSystemKey(key, quarterStep: quarterStep)
            cachedBrightness = next
            brightnessTarget = next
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
    public func adjustKeyLight(by delta: Double, postMediaKey: Bool, quarterStep: Bool = false) -> Double {
        if postMediaKey {
            let key: Int32 = delta >= 0 ? NX_KEYTYPE_ILLUMINATION_UP : NX_KEYTYPE_ILLUMINATION_DOWN
            postSystemKey(key, quarterStep: quarterStep)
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
        postSystemKey(key, quarterStep: quarterStep)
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

    /// Queries the current Now Playing state via MediaRemote (with playback-rate fallback).
    public func fetchIsPlaying(completion: @escaping (Bool?) -> Void) {
        let q = DispatchQueue.global(qos: .userInteractive)
        if let mrGetIsPlaying {
            mrGetIsPlaying(q) { playing in
                completion(playing)
            }
            return
        }
        if let mrGetNowPlayingInfo {
            mrGetNowPlayingInfo(q) { info in
                guard let dict = info as? [String: Any],
                      let rate = dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber else {
                    completion(nil)
                    return
                }
                completion(rate.doubleValue > 0.001)
            }
            return
        }
        completion(nil)
    }

    // MARK: - Focus-First Media Resolver

    private static let targetedMediaBundles: Set<String> = [
        "com.colliderli.iina",
        "com.apple.QuickTimePlayerX",
        "com.apple.Music",
        "com.spotify.client"
    ]

    public func frontmostMediaKey() -> String {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "__global__"
    }

    private func focusedMediaBundleID() -> String? {
        guard let bid = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              Self.targetedMediaBundles.contains(bid) else {
            return nil
        }
        return bid
    }

    @discardableResult
    private func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        let script = NSAppleScript(source: source)
        let result = script?.executeAndReturnError(&error)
        if error != nil { return nil }
        return result?.stringValue
    }

    private func toggleTargetedApp(_ bundleID: String, fallbackIsPlaying: Bool, completion: @escaping (NowPlayingSnapshot) -> Void) {
        seekQueue.async { [weak self] in
            guard let self else { return }
            let script: String?
            let titleScript: String?
            switch bundleID {
            case "com.apple.Music":
                script = "tell application \"Music\" to playpause\ndelay 0.12\ntell application \"Music\" to if player state is playing then return \"playing\" else return \"paused\""
                titleScript = "tell application \"Music\" to return name of current track"
            case "com.spotify.client":
                script = "tell application \"Spotify\" to playpause\ndelay 0.12\ntell application \"Spotify\" to if player state is playing then return \"playing\" else return \"paused\""
                titleScript = "tell application \"Spotify\" to return name of current track"
            case "com.apple.QuickTimePlayerX":
                script = "tell application \"QuickTime Player\" to if (count of documents) > 0 then\nif playing of front document then\npause front document\nreturn \"paused\"\nelse\nplay front document\nreturn \"playing\"\nend if\nend if"
                titleScript = "tell application \"QuickTime Player\" to if (count of documents) > 0 then return name of front document"
            case "com.colliderli.iina":
                // IINA supports standard Space toggle when frontmost
                script = nil
                titleScript = nil
            default:
                script = nil
                titleScript = nil
            }

            if let script, let state = self.runAppleScript(script) {
                let title = titleScript.flatMap { self.runAppleScript($0) } ?? ""
                let snap = NowPlayingSnapshot(title: title, artist: "", duration: 0, elapsed: 0, isPlaying: state == "playing", artwork: nil)
                self.seekLock.lock()
                self._latestNowPlaying = snap
                self.seekLock.unlock()
                completion(snap)
                return
            }

            // Fallback for IINA when frontmost: post Space key directly if trusted
            if bundleID == "com.colliderli.iina" && AXIsProcessTrusted() {
                self.postKeyCombo(keyCode: 49, flags: [])
                var snap = self.latestNowPlaying
                snap.title = snap.title.isEmpty ? "IINA" : snap.title
                snap.isPlaying = !fallbackIsPlaying
                completion(snap)
                return
            }

            self.sendSeekHelperLine("TOGGLE\n")
        }
    }

    private func skipTargetedApp(_ bundleID: String, forward: Bool) -> Bool {
        let script: String?
        switch bundleID {
        case "com.apple.Music":
            script = forward ? "tell application \"Music\" to next track" : "tell application \"Music\" to previous track"
        case "com.spotify.client":
            script = forward ? "tell application \"Spotify\" to next track" : "tell application \"Spotify\" to previous track"
        case "com.apple.QuickTimePlayerX":
            script = forward ? "tell application \"QuickTime Player\" to if (count of documents) > 0 then set current time of front document to (current time of front document) + 10" : "tell application \"QuickTime Player\" to if (count of documents) > 0 then set current time of front document to max(0, (current time of front document) - 10)"
        default:
            script = nil
        }
        guard let script else { return false }
        return runAppleScript(script) != nil
    }

    /// Reads current playing state via Apple-signed `seek_helper.swift` (MediaRemote),
    /// prioritizes the focused media app, toggles play/pause, and reports the VERIFIED state.
    public func togglePlayPause(fallbackIsPlaying: Bool, completion: @escaping (NowPlayingSnapshot) -> Void) {
        if let bid = focusedMediaBundleID() {
            toggleTargetedApp(bid, fallbackIsPlaying: fallbackIsPlaying, completion: completion)
            return
        }

        seekLock.lock()
        toggleGeneration &+= 1
        let gen = toggleGeneration
        pendingToggleCompletion = completion
        let helperAlive = (seekProcess?.isRunning == true && seekStdin != nil)
        seekLock.unlock()

        sendSeekHelperLine("TOGGLE\n")

        // Only fire a fallback toggle if seek_helper isn't running — avoids double-toggling
        // and inverted play/pause icons caused by racing the helper response.
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self else { return }
            self.seekLock.lock()
            guard self.toggleGeneration == gen, let cb = self.pendingToggleCompletion else {
                self.seekLock.unlock()
                return
            }
            self.pendingToggleCompletion = nil
            let stillAlive = (self.seekProcess?.isRunning == true && self.seekStdin != nil)
            var snap = self._latestNowPlaying
            self.seekLock.unlock()
            if !helperAlive && !stillAlive {
                self.playPause()
                snap.isPlaying = !fallbackIsPlaying
            }
            cb(snap)
        }
    }

    public func refreshNowPlaying() {
        sendSeekHelperLine("NOWPLAYING\n")
    }

    public func skipTrack(forward: Bool) {
        if let bid = focusedMediaBundleID(), skipTargetedApp(bid, forward: forward) {
            return
        }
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

        // Parse newline-delimited helper responses (NP / TOGGLED / OK)
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty, let self else { return }
            self.handleSeekHelperOutput(chunk)
        }
    }

    private func handleSeekHelperOutput(_ chunk: Data) {
        seekLock.lock()
        seekStdoutBuffer.append(chunk)
        var lines: [String] = []
        while let nlIndex = seekStdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = seekStdoutBuffer.prefix(upTo: nlIndex)
            seekStdoutBuffer.removeSubrange(seekStdoutBuffer.startIndex...nlIndex)
            if let s = String(data: lineData, encoding: .utf8) {
                lines.append(s.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        seekLock.unlock()

        for line in lines {
            if line.hasPrefix("NP ") {
                let jsonStr = String(line.dropFirst(3))
                if let snap = parseNowPlayingJSON(jsonStr) {
                    seekLock.lock()
                    _latestNowPlaying = snap
                    seekLock.unlock()
                }
            } else if line.hasPrefix("TOGGLED ") {
                let jsonStr = String(line.dropFirst(8))
                let parsed = parseNowPlayingJSON(jsonStr)
                seekLock.lock()
                if let parsed {
                    _latestNowPlaying = parsed
                }
                let snap = _latestNowPlaying
                let cb = pendingToggleCompletion
                pendingToggleCompletion = nil
                seekLock.unlock()
                cb?(snap)
            } else if line.hasPrefix("OK ") {
                let parts = line.split(separator: " ")
                if parts.count >= 3, let elapsed = Double(parts[1]), let duration = Double(parts[2]) {
                    seekLock.lock()
                    _latestNowPlaying.elapsed = elapsed
                    _latestNowPlaying.duration = duration
                    seekLock.unlock()
                }
            }
        }
    }

    private func parseNowPlayingJSON(_ jsonStr: String) -> NowPlayingSnapshot? {
        guard let data = jsonStr.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let title = (dict["title"] as? String) ?? ""
        let artist = (dict["artist"] as? String) ?? ""
        let duration = (dict["duration"] as? NSNumber)?.doubleValue ?? 0
        let elapsed = (dict["elapsed"] as? NSNumber)?.doubleValue ?? 0
        let playing = (dict["playing"] as? Bool) ?? false
        var artwork: NSImage?
        if let b64 = dict["artworkBase64"] as? String,
           !b64.isEmpty,
           let imgData = Data(base64Encoded: b64) {
            artwork = NSImage(data: imgData)
        }
        return NowPlayingSnapshot(
            title: title,
            artist: artist,
            duration: duration,
            elapsed: elapsed,
            isPlaying: playing,
            artwork: artwork
        )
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

    // MARK: - Corner Actions (14 built-in + custom)

    @discardableResult
    public func executeCornerAction(
        _ action: CornerAction,
        corner: TrackpadCorner? = nil,
        settings: AppSettings = .shared,
        postMediaKey: Bool = false
    ) -> Bool {
        switch action {
        case .doNothing:
            return false
        case .mute:
            toggleMute(postMediaKey: postMediaKey)
            return true
        case .missionControl:
            if !sendCoreDockNotification("com.apple.expose.awake") {
                launchTool("/usr/bin/open", ["-a", "Mission Control"])
            }
            return true
        case .appExpose:
            if !sendCoreDockNotification("com.apple.expose.front.awake") {
                postKeyCombo(keyCode: 125, flags: [.maskControl]) // Ctrl + Down Arrow
            }
            return true
        case .showDesktop:
            if !sendCoreDockNotification("com.apple.showdesktop.awake") {
                postKeyCombo(keyCode: 103, flags: []) // F11
            }
            return true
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
            return true
        case .lockScreen:
            lockScreen()
            return true
        case .screenSaver:
            let saverPath = "/System/Library/CoreServices/ScreenSaverEngine.app"
            if FileManager.default.fileExists(atPath: saverPath) {
                launchTool("/usr/bin/open", [saverPath])
            } else {
                launchTool("/usr/bin/open", ["-a", "ScreenSaverEngine"])
            }
            return true
        case .toggleDarkMode:
            launchTool("/usr/bin/osascript", ["-e", "tell app \"System Events\" to tell appearance preferences to set dark mode to not dark mode"])
            return true
        case .screenshotSelection:
            triggerNativeScreenshot()
            return true
        case .playPause:
            playPause()
            return true
        case .nextTrack:
            skipTrack(forward: true)
            return true
        case .previousTrack:
            skipTrack(forward: false)
            return true
        case .customShortcut:
            guard let corner, let shortcut = settings.customShortcut(for: corner) else { return false }
            return performShortcut(shortcut)
        case .openApp:
            guard let corner, let path = settings.customAppPath(for: corner) else { return false }
            return openApplication(at: path)
        case .openURL:
            guard let corner, let url = AppSettings.normalizeURLString(settings.customURL(for: corner)) else { return false }
            return openURL(url)
        }
    }

    private func triggerNativeScreenshot() {
        if AXIsProcessTrusted() {
            // Native macOS interactive selection -> clipboard (Ctrl+Cmd+Shift+4).
            // Handled by WindowServer / screencaptureui so TCC never blames Edge Control.
            postKeyCombo(keyCode: 21, flags: [.maskCommand, .maskShift, .maskControl])
            return
        }
        // Fallback that needs no Accessibility and runs as Apple's own Screenshot.app process.
        let screenshotApp = "/System/Applications/Utilities/Screenshot.app"
        if FileManager.default.fileExists(atPath: screenshotApp) {
            launchTool("/usr/bin/open", [screenshotApp])
        } else {
            launchTool("/usr/bin/open", ["-a", "Screenshot"])
        }
    }

    @discardableResult
    public func performShortcut(_ shortcut: CustomShortcut) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        postKeyCombo(keyCode: CGKeyCode(shortcut.keyCode), flags: CGEventFlags(rawValue: shortcut.modifiers))
        return true
    }

    @discardableResult
    public func openApplication(at path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
        return true
    }

    @discardableResult
    public func openURL(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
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

    private func postSystemKey(_ key: Int32, quarterStep: Bool = false) {
        if postHIDSystemKey(key, quarterStep: quarterStep) {
            return
        }
        func send(down: Bool) {
            let state: Int32 = down ? 0xa00 : 0xb00
            let data1 = (key << 16) | state
            var flags = NSEvent.ModifierFlags(rawValue: UInt(state))
            if quarterStep {
                flags.insert([.shift, .option])
            }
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

    private func postHIDSystemKey(_ key: Int32, quarterStep: Bool = false) -> Bool {
        guard hidConnect != 0 else { return false }
        let modFlags: UInt32 = quarterStep ? UInt32(NX_SHIFTMASK | NX_ALTERNATEMASK) : 0
        func send(down: Bool) -> kern_return_t {
            var event = NXEventData()
            event.compound.subType = Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS)
            event.compound.misc.L.0 = (key << 16) | (down ? 0xa00 : 0xb00)
            let loc = IOGPoint(x: 0, y: 0)
            return IOHIDPostEvent(hidConnect, UInt32(NX_SYSDEFINED), loc, &event, UInt32(kNXEventDataVersion), modFlags, 0)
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
