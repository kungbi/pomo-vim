import Foundation

@main enum UpdateTests {
    @MainActor static func main() async throws {
        let fixture = """
        {"tag_name":"v1.10.0","prerelease":false,"draft":false,"assets":[
            {"name":"PomoVim-1.10.0.dmg","size":100,"state":"uploaded","browser_download_url":"https://example.org/evil"}
        ]}
        """
        func parse(_ json: String, status: Int = 200) throws -> PomoRelease {
            try PomoRelease.parse(Data(json.utf8), status: status)
        }
        let release = try parse(fixture)
        precondition(release.isNewer(than: "1.9.9") && !release.isNewer(than: "1.10"))
        precondition(!release.isNewer(than: "1.10.0") && !release.isNewer(than: "2.0.0"))
        precondition(release.download?.absoluteString == "https://github.com/kungbi/pomo-vim/releases/download/v1.10.0/PomoVim-1.10.0.dmg")
        precondition(release.page.absoluteString == "https://github.com/kungbi/pomo-vim/releases/tag/v1.10.0")
        for value in ["v", "1", "v1.10.0-beta", "v1.10.0/path", "v1..0", "1.+1.0", "-1.1", "1.02", "1.2.3.4"] {
            precondition(PomoRelease(tag: value, hasDMG: true) == nil)
        }
        print("PASS  Numeric release comparison, strict version parsing and repository-only DMG links")
        for (key, value) in [("uploaded", "new"), ("100", "0"), ("PomoVim-", "other-")] {
            let noAsset = try parse(fixture.replacingOccurrences(of: key, with: value))
            precondition(noAsset.download == nil && noAsset.page == release.page)
        }
        for flag in ["prerelease","draft"] {
            let json = fixture.replacingOccurrences(of: "\"\(flag)\":false", with: "\"\(flag)\":true")
            precondition((try? parse(json)) == nil)
        }
        for code in [403,404,429,500] { precondition((try? parse(fixture, status: code)) == nil) }
        precondition((try? parse("{}")) == nil)
        print("PASS  Drafts, prereleases, incomplete assets, malformed responses and HTTP errors")

        let suite = "PomoVim-UpdateTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var count = 0
        var offline = false
        let fetch: () async throws -> PomoRelease = {
            count += 1
            if offline { throw URLError(.notConnectedToInternet) }
            return release
        }
        let start = Date()
        let checker = UpdateChecker(defaults: defaults, installed: "1.6.0", fetch: fetch)
        await checker.check(now: start)
        await checker.check(now: start + 86399)
        precondition(count == 1 && checker.available == release && checker.errorMessage == nil)
        let reopened = UpdateChecker(defaults: defaults, installed: "1.6.0", fetch: fetch)
        await reopened.check(now: start + 120)
        precondition(count == 1 && reopened.available == release)
        await reopened.check(now: start + 86400)
        precondition(count == 2)
        reopened.automatic = false
        let upgraded = UpdateChecker(defaults: defaults, installed: "1.10.0", fetch: fetch)
        await upgraded.check(now: start + 172800)
        precondition(count == 2 && upgraded.available == nil && !upgraded.automatic)
        await upgraded.check(manual: true, now: start + 172800)
        precondition(count == 3 && upgraded.available == nil && upgraded.errorMessage == nil)
        print("PASS  Daily checks, persisted opt-out, cached upgrades and manual refresh")
        offline = true
        await checker.check(manual: true, now: start + 180000)
        precondition(checker.errorMessage != nil && checker.available == release && !checker.checking)
        await checker.check(now: start + 180400)
        precondition(count == 4)
        offline = false
        await checker.check(now: start + 183600)
        precondition(count == 5 && checker.errorMessage == nil)
        let preview = UpdateChecker(defaults: nil, installed: "1.6.0", fetch: fetch)
        await preview.check()
        precondition(count == 5)
        print("PASS  Offline retry delay, recovery and no automatic network checks in previews")
    }
}
