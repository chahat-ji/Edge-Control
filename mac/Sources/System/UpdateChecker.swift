import AppKit
import CryptoKit
import Foundation
import ServiceManagement

/// Commercial-style, zero-dependency software updater backed by official GitHub Releases.
/// Supports in-place bundle replacement and automatic relaunch, with DMG fallback for read-only locations.
public final class UpdateChecker: ObservableObject {
    public enum Status: Equatable {
        case idle
        case checking
        case upToDate(String)
        case available(version: String, zipURL: URL?, dmgURL: URL?, sha256: String?, pageURL: URL)
        case downloading(version: String, progress: Double)
        case installing(version: String)
        case downloaded(URL)
        case error(String)
    }

    private enum UpdateError: LocalizedError {
        case downloadFailed
        case checksumMismatch
        case extractionFailed(String)
        case bundleNotFound
        case invalidBundle(String)

        var errorDescription: String? {
            switch self {
            case .downloadFailed: return "Download failed — try again"
            case .checksumMismatch: return "Update verification failed"
            case .extractionFailed(let detail): return "Unpack failed: \(detail)"
            case .bundleNotFound: return "No app bundle found in update"
            case .invalidBundle(let detail): return "Invalid update: \(detail)"
            }
        }
    }

    private static let releaseRepo = "chahat-ji/motionpad"
    private static let defaultBundleID = "com.local.motionpad"

    @Published public var status: Status = .idle
    @Published public var dismissedVersion: String?

    public var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
    }

    private var currentBundleID: String {
        Bundle.main.bundleIdentifier ?? Self.defaultBundleID
    }

    public init() {}

    /// Pure semantic version comparison ("1.2.0" > "1.1.9", ignores leading "v").
    public static func isNewer(remote: String, current: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
                .drop(while: { $0 == "v" || $0 == "V" })
            return trimmed.split(separator: ".").map { Int($0) ?? 0 }
        }
        let r = parts(remote)
        let c = parts(current)
        let n = max(r.count, c.count)
        for i in 0..<n {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    /// Parses GitHub asset digest strings like "sha256:abcdef...".
    public static func parseSHA256Digest(_ digest: String?) -> String? {
        guard let digest = digest?.trimmingCharacters(in: .whitespacesAndNewlines),
              !digest.isEmpty else { return nil }
        let lower = digest.lowercased()
        let hex = lower.hasPrefix("sha256:") ? String(lower.dropFirst("sha256:".count)) : lower
        guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return hex
    }

    /// Returns true if the running `.app` bundle can be safely replaced in place.
    public static func canReplaceInPlace(appURL: URL, fileManager: FileManager = .default) -> Bool {
        let standardized = appURL.standardizedFileURL
        guard standardized.pathExtension == "app" else { return false }
        let path = standardized.path
        if path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") {
            return false
        }
        let parentDir = standardized.deletingLastPathComponent()
        return fileManager.isWritableFile(atPath: parentDir.path)
    }

    /// Single-quotes a string for safe inclusion in a POSIX `/bin/sh` script.
    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    /// Generates the detached POSIX shell script that waits for `pid` to exit,
    /// atomically swaps `targetApp` with `stagedApp` (with rollback), removes temp files, and relaunches.
    static func buildSwapScript(
        pid: Int32,
        targetApp: URL,
        stagedApp: URL,
        backupApp: URL,
        workDir: URL,
        scriptFile: URL
    ) -> String {
        let targetQ = shellQuote(targetApp.path)
        let stagedQ = shellQuote(stagedApp.path)
        let backupQ = shellQuote(backupApp.path)
        let workQ = shellQuote(workDir.path)
        let scriptQ = shellQuote(scriptFile.path)

        return """
        #!/bin/sh
        PID=\(pid)
        TARGET=\(targetQ)
        STAGED=\(stagedQ)
        BACKUP=\(backupQ)
        WORKDIR=\(workQ)
        SCRIPT=\(scriptQ)

        # Wait up to ~15s for the current process to exit cleanly
        COUNT=0
        while kill -0 "$PID" 2>/dev/null; do
            COUNT=$((COUNT + 1))
            if [ "$COUNT" -ge 150 ]; then
                exit 1
            fi
            sleep 0.1
        done

        rm -rf "$BACKUP"

        if mv "$TARGET" "$BACKUP"; then
            if mv "$STAGED" "$TARGET"; then
                rm -rf "$BACKUP"
            else
                # Roll back to the previous app bundle on failure
                mv "$BACKUP" "$TARGET" 2>/dev/null || true
            fi
        fi

        rm -rf "$WORKDIR"
        rm -f "$SCRIPT"

        open "$TARGET" >/dev/null 2>&1 || true
        """
    }

    @MainActor
    public func checkForUpdates(silent: Bool = false) async {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.releaseRepo)/releases/latest") else {
            return
        }

        status = .checking
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("MotionPad/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                status = silent ? .idle : .error("No updates available right now")
                return
            }

            struct Asset: Decodable {
                let name: String
                let browser_download_url: String
                let digest: String?
            }
            struct Release: Decodable {
                let tag_name: String
                let html_url: String
                let assets: [Asset]?
            }

            let release = try JSONDecoder().decode(Release.self, from: data)
            if Self.isNewer(remote: release.tag_name, current: currentVersion),
               let pageURL = URL(string: release.html_url) {
                let assets = release.assets ?? []
                let zipAsset = assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
                let dmgAsset = assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
                let zipURL = zipAsset.flatMap { URL(string: $0.browser_download_url) }
                let dmgURL = dmgAsset.flatMap { URL(string: $0.browser_download_url) }
                let chosenDigest = zipURL != nil
                    ? Self.parseSHA256Digest(zipAsset?.digest)
                    : Self.parseSHA256Digest(dmgAsset?.digest)

                status = .available(
                    version: release.tag_name,
                    zipURL: zipURL,
                    dmgURL: dmgURL,
                    sha256: chosenDigest,
                    pageURL: pageURL
                )
            } else {
                status = .upToDate(currentVersion)
            }
        } catch {
            status = silent ? .idle : .error("Unable to check for updates")
        }
    }

    /// Downloads the update archive, verifies it, atomically replaces the running `.app`, and relaunches.
    /// Falls back to downloading and opening the DMG if the running bundle is in a read-only location.
    @MainActor
    public func downloadAndInstall(
        version: String,
        zipURL: URL?,
        dmgURL: URL?,
        expectedSHA256: String?,
        fallbackPageURL: URL
    ) async {
        let downloadURL = zipURL ?? dmgURL
        guard let downloadURL else {
            NSWorkspace.shared.open(fallbackPageURL)
            return
        }

        let currentAppURL = Bundle.main.bundleURL.standardizedFileURL
        let inPlaceAllowed = Self.canReplaceInPlace(appURL: currentAppURL)

        // If we cannot replace the running bundle in place (e.g., running from a DMG or read-only dir),
        // fall back to downloading and opening the DMG for manual install.
        if !inPlaceAllowed {
            await downloadAndOpenFallback(version: version, url: dmgURL ?? downloadURL)
            return
        }

        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("MotionPadUpdate-\(UUID().uuidString)", isDirectory: true)
        var stagedAppURL: URL?

        status = .downloading(version: version, progress: 0.05)

        do {
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            let archiveURL = workDir.appendingPathComponent(downloadURL.lastPathComponent)

            try await downloadFile(from: downloadURL, to: archiveURL) { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    self.status = .downloading(version: version, progress: progress)
                }
            }

            if let expectedSHA256 {
                let actualSHA256 = try Self.sha256Hex(of: archiveURL)
                guard actualSHA256 == expectedSHA256 else {
                    throw UpdateError.checksumMismatch
                }
            }

            status = .installing(version: version)

            let candidateApp = try await Task.detached(priority: .userInitiated) {
                try Self.extractAppBundle(from: archiveURL, workDir: workDir)
            }.value

            // Verify bundle metadata & executable before touching the installed app
            try Self.verifyAppBundle(at: candidateApp, expectedBundleID: currentBundleID)

            // Stage the new bundle in the same directory as the running app so `mv` is atomic on the same volume
            let parentDir = currentAppURL.deletingLastPathComponent()
            let token = UUID().uuidString.prefix(8)
            let staged = parentDir.appendingPathComponent(".\(currentAppURL.lastPathComponent).update-\(token)", isDirectory: true)
            let backup = parentDir.appendingPathComponent(".\(currentAppURL.lastPathComponent).backup-\(token)", isDirectory: true)

            try fm.copyItem(at: candidateApp, to: staged)
            stagedAppURL = staged

            // Best-effort clear of quarantine xattr so Gatekeeper doesn't interrupt relaunch
            _ = try? Self.runTool("/usr/bin/xattr", arguments: ["-dr", "com.apple.quarantine", staged.path])

            // Verify the staged copy as well
            try Self.verifyAppBundle(at: staged, expectedBundleID: currentBundleID)

            let scriptURL = fm.temporaryDirectory.appendingPathComponent("motionpad_update_\(token).sh")
            let script = Self.buildSwapScript(
                pid: ProcessInfo.processInfo.processIdentifier,
                targetApp: currentAppURL,
                stagedApp: staged,
                backupApp: backup,
                workDir: workDir,
                scriptFile: scriptURL
            )
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

            // Launch detached helper process and terminate this instance so it can swap the bundle cleanly
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [scriptURL.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            try process.run()

            // Give the helper process a moment to spawn before terminating
            try? await Task.sleep(nanoseconds: 150_000_000)
            NSApp.terminate(nil)
        } catch {
            if let stagedAppURL {
                try? fm.removeItem(at: stagedAppURL)
            }
            try? fm.removeItem(at: workDir)
            let message = (error as? LocalizedError)?.errorDescription ?? "Update failed — try again"
            status = .error(message)
        }
    }

    @MainActor
    private func downloadAndOpenFallback(version: String, url: URL) async {
        status = .downloading(version: version, progress: 0.1)
        do {
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let destURL = downloads.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: destURL)

            try await downloadFile(from: url, to: destURL) { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    self.status = .downloading(version: version, progress: progress)
                }
            }

            status = .downloaded(destURL)
            NSWorkspace.shared.open(destURL)
        } catch {
            status = .error("Download failed — try again")
        }
    }

    private func downloadFile(
        from url: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.setValue("MotionPad/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw UpdateError.downloadFailed
        }

        let expectedLength = http.expectedContentLength
        FileManager.default.createFile(atPath: destinationURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destinationURL)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)
        var received: Int64 = 0
        var lastReportedProgress: Double = -1

        for try await byte in bytes {
            buffer.append(byte)
            received += 1
            if buffer.count >= 64 * 1024 {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                if expectedLength > 0 {
                    let progress = min(0.98, Double(received) / Double(expectedLength))
                    if progress - lastReportedProgress >= 0.02 {
                        lastReportedProgress = progress
                        onProgress(progress)
                    }
                }
            }
        }

        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
        onProgress(1.0)
    }

    private static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Extracts a `.zip` (via `ditto`) or mounts a `.dmg` (via `hdiutil`) and copies out the `.app` bundle.
    private static func extractAppBundle(from archiveURL: URL, workDir: URL) throws -> URL {
        let ext = archiveURL.pathExtension.lowercased()
        let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        if ext == "zip" {
            let result = try runTool("/usr/bin/ditto", arguments: ["-xk", archiveURL.path, extractDir.path])
            guard result.exitCode == 0 else {
                throw UpdateError.extractionFailed("ditto exited \(result.exitCode)")
            }
            guard let app = findAppBundle(in: extractDir) else {
                throw UpdateError.bundleNotFound
            }
            return app
        } else if ext == "dmg" {
            let mountResult = try runTool(
                "/usr/bin/hdiutil",
                arguments: ["attach", "-nobrowse", "-readonly", "-plist", archiveURL.path]
            )
            guard mountResult.exitCode == 0,
                  let mountPoint = parseMountPoint(from: mountResult.stdout) else {
                throw UpdateError.extractionFailed("could not mount DMG")
            }

            defer {
                _ = try? runTool("/usr/bin/hdiutil", arguments: ["detach", "-quiet", mountPoint.path])
            }

            guard let mountedApp = findAppBundle(in: mountPoint) else {
                throw UpdateError.bundleNotFound
            }

            let copiedApp = extractDir.appendingPathComponent(mountedApp.lastPathComponent, isDirectory: true)
            try FileManager.default.copyItem(at: mountedApp, to: copiedApp)
            return copiedApp
        } else {
            throw UpdateError.extractionFailed("unsupported archive format")
        }
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        let apps = entries.filter { $0.pathExtension.lowercased() == "app" }
        if let preferred = apps.first(where: { $0.lastPathComponent == "Motion Pad.app" }) {
            return preferred
        }
        return apps.first
    }

    private static func parseMountPoint(from plistData: Data) -> URL? {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            return nil
        }
        for entity in entities {
            if let path = entity["mount-point"] as? String, !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return nil
    }

    private static func verifyAppBundle(at appURL: URL, expectedBundleID: String) throws {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw UpdateError.invalidBundle("missing Info.plist")
        }

        guard let bundleID = info["CFBundleIdentifier"] as? String, bundleID == expectedBundleID else {
            throw UpdateError.invalidBundle("bundle identifier mismatch")
        }

        guard let executableName = info["CFBundleExecutable"] as? String else {
            throw UpdateError.invalidBundle("missing executable entry")
        }

        let executableURL = appURL.appendingPathComponent("Contents/MacOS/\(executableName)")
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw UpdateError.invalidBundle("executable not runnable")
        }

        let verifyResult = try runTool("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", appURL.path])
        if verifyResult.exitCode != 0 {
            throw UpdateError.invalidBundle("code signature check failed")
        }
    }

    private static func runTool(_ launchPath: String, arguments: [String]) throws -> (exitCode: Int32, stdout: Data, stderr: Data) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        let stdout = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return (process.terminationStatus, stdout, stderr)
    }
}

/// Native macOS 13+ Open at Login helper using SMAppService.
public enum LoginItemHelper {
    public static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @discardableResult
    public static func setEnabled(_ enabled: Bool) -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}
