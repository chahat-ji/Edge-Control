import AppKit
import Foundation
import ServiceManagement

/// Commercial-style, zero-dependency software updater backed by official GitHub Releases.
/// Release source is hardcoded for distribution builds and not editable by end users.
public final class UpdateChecker: ObservableObject {
    public enum Status: Equatable {
        case idle
        case checking
        case upToDate(String)
        case available(version: String, dmgURL: URL?, pageURL: URL)
        case downloading(version: String, progress: Double)
        case downloaded(URL)
        case error(String)
    }

    private static let releaseRepo = "chahat-ji/Edge-Control"

    @Published public var status: Status = .idle

    public var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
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

    @MainActor
    public func checkForUpdates(silent: Bool = false) async {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.releaseRepo)/releases/latest") else {
            return
        }

        status = .checking
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("EdgeControl/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                status = silent ? .idle : .error("No updates available right now")
                return
            }

            struct Asset: Decodable {
                let name: String
                let browser_download_url: String
            }
            struct Release: Decodable {
                let tag_name: String
                let html_url: String
                let assets: [Asset]?
            }

            let release = try JSONDecoder().decode(Release.self, from: data)
            if Self.isNewer(remote: release.tag_name, current: currentVersion),
               let pageURL = URL(string: release.html_url) {
                let dmgURL = release.assets?
                    .first(where: { $0.name.lowercased().hasSuffix(".dmg") })
                    .flatMap { URL(string: $0.browser_download_url) }
                status = .available(version: release.tag_name, dmgURL: dmgURL, pageURL: pageURL)
            } else {
                status = .upToDate(currentVersion)
            }
        } catch {
            status = silent ? .idle : .error("Unable to check for updates")
        }
    }

    @MainActor
    public func downloadAndOpen(version: String, dmgURL: URL?, fallbackPageURL: URL) async {
        guard let dmgURL else {
            NSWorkspace.shared.open(fallbackPageURL)
            return
        }

        status = .downloading(version: version, progress: 0.15)
        do {
            let (tempURL, _) = try await URLSession.shared.download(from: dmgURL)
            status = .downloading(version: version, progress: 0.90)

            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let destURL = downloads.appendingPathComponent(dmgURL.lastPathComponent)
            try? FileManager.default.removeItem(at: destURL)
            try FileManager.default.moveItem(at: tempURL, to: destURL)

            status = .downloaded(destURL)
            NSWorkspace.shared.open(destURL)
        } catch {
            status = .error("Download failed — try again")
        }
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
