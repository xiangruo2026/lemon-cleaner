import Foundation

struct SemVer: Comparable, Sendable {
    var major: Int
    var minor: Int
    var patch: Int

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }

    static func parse(_ raw: String) -> SemVer? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        if let dash = text.firstIndex(of: "-") { text = String(text[..<dash]) }
        if let plus = text.firstIndex(of: "+") { text = String(text[..<plus]) }
        let pieces = text.split(separator: ".")
        guard let major = pieces.first.flatMap({ Int($0) }), major >= 0 else { return nil }
        let minor = pieces.count > 1 ? (Int(pieces[1]) ?? -1) : 0
        let patch = pieces.count > 2 ? (Int(pieces[2]) ?? -1) : 0
        guard minor >= 0, patch >= 0 else { return nil }
        return SemVer(major: major, minor: minor, patch: patch)
    }
}

enum UpdateResult: Equatable {
    case upToDate(String)
    case available(version: String, url: URL)
    case nonePublished
    case failed(String)
}

enum UpdateChecker {
    private static let endpoint = URL(string: "https://api.github.com/repos/xiangruo2026/lemon-cleaner/releases?per_page=30")!

    static var localVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    static func check() async -> UpdateResult {
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 20
        request.setValue("Qingling/\(localVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failed("检查失败") }
            if http.statusCode == 404 { return .nonePublished }
            guard http.statusCode == 200 else { return .failed("检查失败（\(http.statusCode)）") }
            let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
            let ranked = releases.compactMap { release -> (SemVer, GitHubRelease)? in
                guard !release.draft, !release.prerelease else { return nil }
                guard release.tag_name.lowercased().hasPrefix("qingling-") else { return nil }
                let rest = String(release.tag_name.dropFirst("qingling-".count))
                guard let version = SemVer.parse(rest) else { return nil }
                return (version, release)
            }.sorted { $0.0 > $1.0 }
            guard let best = ranked.first else { return .nonePublished }
            guard let local = SemVer.parse(localVersion), let page = URL(string: best.1.html_url) else {
                return .failed("无法识别版本号")
            }
            if best.0 > local {
                return .available(version: best.1.tag_name, url: page)
            }
            return .upToDate(localVersion)
        } catch {
            return .failed("检查失败，请稍后再试")
        }
    }
}

private struct GitHubRelease: Decodable {
    let tag_name: String
    let html_url: String
    let draft: Bool
    let prerelease: Bool
}
