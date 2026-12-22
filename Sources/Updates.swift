import Foundation
import Combine

/// Only stable, numeric releases from this repository can produce a download link.
struct PomoRelease: Equatable {
    static let repository = "kungbi/pomo-vim"
    static let releasesURL = URL(string: "https://github.com/\(repository)/releases")!
    static let endpoint = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!

    let tag: String
    let version: String
    let components: [Int]
    let hasDMG: Bool
    var page: URL { Self.releasesURL.appendingPathComponent("tag/\(tag)") }
    var download: URL? {
        hasDMG ? Self.releasesURL.appendingPathComponent("download/\(tag)/PomoVim-\(version).dmg") : nil
    }

    init?(tag: String, hasDMG: Bool) {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = version.components(separatedBy: ".")
        let numbers = parts.compactMap(Int.init)
        guard (2...3).contains(parts.count), numbers.count == parts.count,
              numbers.allSatisfy({ $0 >= 0 }), numbers.map(String.init) == parts else { return nil }
        self.tag = tag
        self.version = version
        self.components = numbers.count == 2 ? numbers + [0] : numbers
        self.hasDMG = hasDMG
    }

    func isNewer(than installed: String) -> Bool {
        guard let current = Self(tag: installed, hasDMG: false) else { return false }
        return current.components.lexicographicallyPrecedes(components)
    }

    enum Problem: Error { case missing, limited, invalid }

    static func parse(_ data: Data, status: Int) throws -> Self {
        struct Asset: Decodable { let name, state: String; let size: Int }
        struct Response: Decodable {
            let tag_name: String
            let draft, prerelease: Bool
            let assets: [Asset]
        }
        switch status {
        case 404: throw Problem.missing
        case 403, 429: throw Problem.limited
        case 200: break
        default: throw Problem.invalid
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              !response.draft, !response.prerelease,
              let release = Self(tag: response.tag_name, hasDMG: false) else { throw Problem.invalid }
        let uploaded = response.assets.contains {
            $0.state == "uploaded" && $0.size > 0 && $0.name == "PomoVim-\(release.version).dmg"
        }
        // Build links locally instead of trusting URLs in the response.
        return Self(tag: release.tag, hasDMG: uploaded)!
    }

    static func fetch() async throws -> Self {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 20
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PomoVim-macOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == endpoint else { throw Problem.invalid }
        return try parse(data, status: http.statusCode)
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    private static let enabledKey = "updates.automatic"
    private static let cacheKey = "updates.lastRelease"
    private struct Cache: Codable {
        let date: Date
        let tag: String
        let hasDMG: Bool
    }
    let installed: String
    private let defaults: UserDefaults?
    private let fetch: () async throws -> PomoRelease
    private var retryAfter = Date.distantPast
    @Published private(set) var checkedAt: Date?
    @Published private(set) var latest: PomoRelease?
    @Published private(set) var checking = false
    @Published private(set) var errorMessage: String?
    @Published var automatic: Bool {
        didSet { defaults?.set(automatic, forKey: Self.enabledKey) }
    }

    var available: PomoRelease? {
        guard let latest, latest.isNewer(than: installed) else { return nil }
        return latest
    }

    init(defaults: UserDefaults?, installed: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0",
         fetch: @escaping () async throws -> PomoRelease = PomoRelease.fetch) {
        self.defaults = defaults
        self.installed = installed
        self.fetch = fetch
        automatic = defaults?.object(forKey: Self.enabledKey) as? Bool ?? true
        if let data = defaults?.data(forKey: Self.cacheKey),
           let cache = try? JSONDecoder().decode(Cache.self, from: data),
           let release = PomoRelease(tag: cache.tag, hasDMG: cache.hasDMG) {
            latest = release
            checkedAt = cache.date
        }
    }

    func check(manual: Bool = false, now: Date = Date()) async {
        guard !checking else { return }
        if !manual {
            guard automatic, defaults != nil, now >= retryAfter else { return }
            if let checkedAt, (0..<86400).contains(now.timeIntervalSince(checkedAt)) { return }
        }
        checking = true
        errorMessage = nil
        defer { checking = false }
        do {
            let release = try await fetch()
            latest = release
            checkedAt = now
            retryAfter = .distantPast
            let cache = Cache(date: now, tag: release.tag, hasDMG: release.hasDMG)
            if let data = try? JSONEncoder().encode(cache) {
                defaults?.set(data, forKey: Self.cacheKey)
            }
        } catch {
            guard !Task.isCancelled else { return }
            retryAfter = now.addingTimeInterval(3600)
            switch error {
            case PomoRelease.Problem.missing: errorMessage = "공개된 릴리스를 찾지 못했어요."
            case PomoRelease.Problem.limited: errorMessage = "GitHub 요청 한도에 도달했어요. 잠시 후 다시 시도하세요."
            case PomoRelease.Problem.invalid: errorMessage = "GitHub에서 버전 정보를 읽을 수 없어요."
            default: errorMessage = "GitHub에 연결할 수 없어요. 인터넷 연결을 확인하세요."
            }
        }
    }
}
