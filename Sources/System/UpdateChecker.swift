import AppKit
import Foundation
import ServiceManagement

/// Tiny zero-dependency GitHub Releases JSON update checker (~15 KB compiled).
public final class UpdateChecker: ObservableObject {
    public enum Status: Equatable {
        case idle
        case checking
        case upToDate(String)
        case available(version: String, url: URL)
        case error(String)
    }

    @Published public var status: Status = .idle

    public var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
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
    public func checkForUpdates(repoSlug: String, silent: Bool = false) async {
        let cleanSlug = repoSlug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanSlug.contains("/"),
              let url = URL(string: "https://api.github.com/repos/\(cleanSlug)/releases/latest") else {
            if !silent {
                status = .error("Set owner/repo in Settings")
            }
            return
        }

        status = .checking
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("EdgeControl/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                status = silent ? .idle : .error("Release not found")
                return
            }
            struct Release: Decodable {
                let tag_name: String
                let html_url: String
            }
            let release = try JSONDecoder().decode(Release.self, from: data)
            if Self.isNewer(remote: release.tag_name, current: currentVersion),
               let pageURL = URL(string: release.html_url) {
                status = .available(version: release.tag_name, url: pageURL)
            } else {
                status = .upToDate(currentVersion)
            }
        } catch {
            status = silent ? .idle : .error("Offline or unreachable")
        }
    }

    public func openRelease(_ url: URL) {
        NSWorkspace.shared.open(url)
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
