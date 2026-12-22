import Foundation

let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
guard let h = dlopen(path, RTLD_NOW),
      let getInfoSym = dlsym(h, "MRMediaRemoteGetNowPlayingInfo"),
      let sendCmdSym = dlsym(h, "MRMediaRemoteSendCommand") else {
    fputs("ERR missing_symbols\n", stdout)
    fflush(stdout)
    exit(1)
}

typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping (CFDictionary?) -> Void) -> Void
typealias SendCmdFn = @convention(c) (UInt32, CFDictionary?) -> Bool

let getInfo = unsafeBitCast(getInfoSym, to: GetInfoFn.self)
let sendCmd = unsafeBitCast(sendCmdSym, to: SendCmdFn.self)

// Optional one-shot mode if passed a delta argument
if CommandLine.arguments.count > 1, let oneShotDelta = Double(CommandLine.arguments[1]) {
    let sem = DispatchSemaphore(value: 0)
    getInfo(DispatchQueue.global()) { raw in
        defer { sem.signal() }
        guard let info = raw as? [String: Any],
              let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue,
              duration > 0 else { exit(1) }
        let elapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
        let current = (info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date).map { rate > 0 ? elapsed + Date().timeIntervalSince($0) * rate : elapsed } ?? elapsed
        let target = max(0, min(duration, current + oneShotDelta))
        _ = sendCmd(24, ["kMRMediaRemoteOptionPlaybackPosition": target] as CFDictionary)
        print(String(format: "OK %.2f %.2f", target, duration))
        fflush(stdout)
    }
    _ = sem.wait(timeout: .now() + 2.0)
    exit(0)
}

// Persistent daemon mode: reads "SEEK <delta>" / "END" lines from stdin.
// Exits cleanly when stdin hits EOF (parent quit).
let workQueue = DispatchQueue(label: "seek_helper.work")
var cachedTarget: Double?
var cachedDuration: Double = 0
var cachedTimestamp: TimeInterval = 0
var pendingDelta: Double = 0
var inFlight = false
let stateLock = NSLock()

func applySeek(_ target: Double, duration: Double) {
    let clamped = max(0, min(duration, target))
    stateLock.lock()
    cachedTarget = clamped
    cachedDuration = duration
    cachedTimestamp = ProcessInfo.processInfo.systemUptime
    stateLock.unlock()

    _ = sendCmd(24, ["kMRMediaRemoteOptionPlaybackPosition": clamped] as CFDictionary)
    print(String(format: "OK %.2f %.2f", clamped, duration))
    fflush(stdout)
}

func flushPending() {
    stateLock.lock()
    let delta = pendingDelta
    pendingDelta = 0
    if delta == 0 {
        inFlight = false
        stateLock.unlock()
        return
    }
    let now = ProcessInfo.processInfo.systemUptime
    let localTarget = (cachedTarget != nil && now - cachedTimestamp < 1.2) ? cachedTarget : nil
    let localDuration = cachedDuration
    stateLock.unlock()

    if let localTarget, localDuration > 0 {
        applySeek(localTarget + delta, duration: localDuration)
        workQueue.asyncAfter(deadline: .now() + 0.045) {
            flushPending()
        }
        return
    }

    getInfo(workQueue) { raw in
        guard let info = raw as? [String: Any],
              let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue,
              duration > 0 else {
            fputs("ERR no_now_playing\n", stdout)
            fflush(stdout)
            stateLock.lock()
            inFlight = false
            stateLock.unlock()
            return
        }

        let elapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
        let current: Double
        if let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date, rate > 0 {
            current = elapsed + Date().timeIntervalSince(ts) * rate
        } else {
            current = elapsed
        }

        applySeek(current + delta, duration: duration)
        workQueue.asyncAfter(deadline: .now() + 0.045) {
            flushPending()
        }
    }
}

print("READY")
fflush(stdout)

while let line = readLine(strippingNewline: true) {
    if line == "END" {
        stateLock.lock()
        cachedTarget = nil
        pendingDelta = 0
        stateLock.unlock()
    } else if line.hasPrefix("SEEK ") {
        let numStr = line.dropFirst(5)
        if let delta = Double(numStr), delta != 0 {
            stateLock.lock()
            pendingDelta += delta
            let shouldStart = !inFlight
            if shouldStart { inFlight = true }
            stateLock.unlock()
            if shouldStart {
                workQueue.async { flushPending() }
            }
        }
    } else if line == "QUIT" {
        break
    }
}
