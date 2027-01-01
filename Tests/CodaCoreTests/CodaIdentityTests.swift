import Foundation
import Testing
@testable import CodaCore

@Suite("Coda product isolation")
struct CodaIdentityTests {
    @Test func releasesAndDevelopmentHaveSeparateNamespaces() {
        #expect(CodaIdentity.namespace(for: "wow.caicai.coda") == "wow.caicai.coda")
        #expect(CodaIdentity.namespace(for: "wow.caicai.coda.dev") == "wow.caicai.coda.dev")
        #expect(CodaIdentity.namespace(for: "sb.moe.kumone.dev") == "wow.caicai.coda")
        #expect(CodaIdentity.namespace(for: nil) == "wow.caicai.coda")
        // Development builds on every device share one sync folder.
        #expect(CodaIdentity.syncDirectoryName(for: "wow.caicai.coda.dev") == "Coda Dev")
        #expect(CodaIdentity.syncDirectoryName(for: "wow.caicai.coda.dev2") == "Coda Dev")
        #expect(CodaIdentity.syncDirectoryName(for: "wow.caicai.coda") == "Coda")
        #expect(CodaPaths.applicationSupport.lastPathComponent == CodaIdentity.namespace)
        #expect(CodaPaths.imageCache.path.contains(CodaIdentity.namespace + "/images"))
    }

    @Test func unreleasedRepositoryHasAnUnderstandableResponse() throws {
        let url = ReleaseChecker.latestURL()
        #expect(url.absoluteString == "https://api.github.com/repos/guaishouxiaoqi/Coda-public/releases/latest")
        let response = try #require(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil))
        do {
            try ReleaseChecker.parseLatest(data: Data(), response: response)
            Issue.record("Expected ReleaseChecker.UpdateError.noRelease for HTTP 404")
        } catch let error as ReleaseChecker.UpdateError {
            #expect(error.errorDescription?.contains("guaishouxiaoqi/Coda-public") == true)
        }
    }

    @Test func newReleaseUsesCodaAsset() throws {
        let url = ReleaseChecker.latestURL()
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let payload = Data(#"{"tag_name":"v0.1.29","html_url":"https://github.com/guaishouxiaoqi/Coda-public/releases/tag/v0.1.29","assets":[{"name":"Coda-iOS-unsigned.ipa","browser_download_url":"https://github.com/guaishouxiaoqi/Coda-public/releases/download/v0.1.29/Coda-iOS-unsigned.ipa"}]}"#.utf8)
        let release = try ReleaseChecker.parseLatest(data: payload, response: response)
        #expect(release.version == "0.1.29")
        #expect(release.url.absoluteString == "https://github.com/guaishouxiaoqi/Coda-public/releases/tag/v0.1.29")
        #expect(release.ipaURL?.lastPathComponent == "Coda-iOS-unsigned.ipa")
    }

    @Test func defaultReleaseRepositoryAndURLPointToOwnFork() {
        #expect(CodaIdentity.releaseRepository == "guaishouxiaoqi/Coda-public")
        #expect(ReleaseChecker.latestURL().absoluteString == "https://api.github.com/repos/guaishouxiaoqi/Coda-public/releases/latest")
        #expect(ReleaseChecker.latestURL(for: "  owner/repo  ").absoluteString == "https://api.github.com/repos/owner/repo/releases/latest")
        #expect(ReleaseChecker.latestURL(for: "   ").absoluteString == "https://api.github.com/repos/guaishouxiaoqi/Coda-public/releases/latest")
    }

    @Test func releaseCheckerComparesNumericDottedVersions() {
        #expect(ReleaseChecker.isNewer("0.1.33", than: "0.1.32") == true)
        #expect(ReleaseChecker.isNewer("0.1.32", than: "0.1.31") == true)
        #expect(ReleaseChecker.isNewer("0.1.10", than: "0.1.9") == true)
        #expect(ReleaseChecker.isNewer("0.2", than: "0.1.28") == true)
        #expect(ReleaseChecker.isNewer("1.0.0", than: "0.9.9") == true)
        #expect(ReleaseChecker.isNewer("0.1.28.1", than: "0.1.28") == true)
        #expect(ReleaseChecker.isNewer("0.1.28.0", than: "0.1.28") == false)
        #expect(ReleaseChecker.isNewer("0.1.28", than: "0.1.28") == false)
        #expect(ReleaseChecker.isNewer("0.1.27", than: "0.1.28") == false)
    }

    @Test func bottomBarStylesExcludeRemovedUpstreamCollapsible() {
        #expect(IOSBottomBarStyle.allCases == [.native, .appleMusicIntegrated, .safariCompact])
        #expect(IOSBottomBarStyle.visibleCases == [.native, .appleMusicIntegrated, .safariCompact])
        #expect(IOSBottomBarStyle(rawValue: "appleMusicCollapsible") == nil)
        #expect(IOSBottomBarStyle(rawValue: "appleMusicIntegrated") == .appleMusicIntegrated)
    }

    @Test func hideEmptyLibraryPlaylistsPolicyFiltersOnlyZeroTrackPlaylistsWhenEnabled() {
        // Disabled: only manually hidden playlists are hidden.
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: false, hideEmpty: false, trackCount: 0) == false)
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: false, hideEmpty: false, trackCount: 12) == false)
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: true, hideEmpty: false, trackCount: 12) == true)

        // Enabled: zero-track playlists are hidden automatically without touching non-empty ones.
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: false, hideEmpty: true, trackCount: 0) == true)
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: false, hideEmpty: true, trackCount: 1) == false)
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: true, hideEmpty: true, trackCount: 8) == true)
        #expect(SettingsManager.shouldHideLibraryPlaylist(isManuallyHidden: true, hideEmpty: true, trackCount: 0) == true)
    }

    @MainActor @Test func hideEmptyLibraryPlaylistsSettingDoesNotAffectManualHiddenIDs() {
        let s = SettingsManager.shared
        let prevHideEmpty = s.hideEmptyLibraryPlaylists
        let prevHiddenIDs = s.hiddenLibraryPlaylistIDs
        defer {
            s.hideEmptyLibraryPlaylists = prevHideEmpty
            s.hiddenLibraryPlaylistIDs = prevHiddenIDs
        }
        s.hiddenLibraryPlaylistIDs = ["netease:100"]
        s.hideEmptyLibraryPlaylists = false
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 100, trackCount: 5) == true)
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 200, trackCount: 0) == false)
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 300, trackCount: 3) == false)

        s.hideEmptyLibraryPlaylists = true
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 100, trackCount: 5) == true)
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 200, trackCount: 0) == true)
        #expect(s.shouldHideLibraryPlaylist(provider: .netease, id: 300, trackCount: 3) == false)
        // Turning auto-hide on must never mutate manual hidden IDs.
        #expect(s.hiddenLibraryPlaylistIDs == ["netease:100"])
    }

    @MainActor @Test func loginTransferRejectsOtherProductBeforeCredentialAccess() throws {
        let account = MusicAccount(id: "netease:42", provider: .netease, userID: "42",
                                   nickname: "Fixture", credentials: ["MUSIC_U": "synthetic"])
        let encoder = JSONEncoder()
        let old = MusicAccountManager.LoginTransfer(format: "kumone-login", version: 1, accounts: [account])
        let text = String(decoding: try encoder.encode(old), as: UTF8.self)
        #expect(throws: (any Error).self) { try MusicAccountManager.decodeLoginTransfer(text) }
        let current = MusicAccountManager.LoginTransfer(format: "coda-login", version: 1, accounts: [account])
        let accepted = try MusicAccountManager.decodeLoginTransfer(String(decoding: try encoder.encode(current), as: UTF8.self))
        #expect(accepted.accounts.first?.id == "netease:42")
    }
}
