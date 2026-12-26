import Foundation

/// A published release that is newer than the running build.
struct AvailableUpdate: Equatable {
    let version: String
    let url: URL
}

/// Looks for a newer version on the project's GitHub releases page.
///
/// Every failure is silent by design: no network, API rate limiting, a private repository
/// and "no releases published yet" are all ordinary states, and a menu bar utility must
/// not nag about any of them.
struct UpdateChecker: Sendable {

    static let releasesEndpoint = URL(
        string: "https://api.github.com/repos/skerjie/XCodeShade/releases/latest"
    )!

    private struct Release: Decodable {
        let tagName: String
        let htmlURL: URL

        private enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }

    private let currentVersion: String
    private let fetch: @Sendable () async throws -> Data

    init(
        currentVersion: String = UpdateChecker.bundleVersion(),
        fetch: @escaping @Sendable () async throws -> Data = UpdateChecker.fetchLatestRelease
    ) {
        self.currentVersion = currentVersion
        self.fetch = fetch
    }

    func latestUpdate() async -> AvailableUpdate? {
        guard
            let data = try? await fetch(),
            let release = try? JSONDecoder().decode(Release.self, from: data),
            // The URL is handed straight to NSWorkspace, so it must not be an arbitrary
            // address that happened to come back in the response body.
            release.htmlURL.scheme == "https",
            release.htmlURL.host == "github.com",
            Self.isNewer(release.tagName, than: currentVersion)
        else { return nil }

        return AvailableUpdate(version: Self.withoutPrefix(release.tagName), url: release.htmlURL)
    }

    // MARK: - Version Comparison

    /// Compares dotted numeric versions, so that 1.10 correctly beats 1.9.
    /// Leading "v" and any suffix such as "-beta" are ignored.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = numericComponents(candidate)
        let rhs = numericComponents(current)

        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    /// "v1.2.0" as people write it: "1.2.0".
    private static func withoutPrefix(_ version: String) -> String {
        String(version.drop(while: { $0 == "v" || $0 == "V" }))
    }

    private static func numericComponents(_ version: String) -> [Int] {
        withoutPrefix(version)
            .split(separator: ".")
            .map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }

    // MARK: - Defaults

    static func bundleVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static func fetchLatestRelease() async throws -> Data {
        var request = URLRequest(url: releasesEndpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
