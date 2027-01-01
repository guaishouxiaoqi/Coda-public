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
        #expect(ReleaseChecker.isNewer("0.1.30", than: "0.1.29") == true)
        #expect(ReleaseChecker.isNewer("0.1.10", than: "0.1.9") == true)
        #expect(ReleaseChecker.isNewer("0.2", than: "0.1.28") == true)
        #expect(ReleaseChecker.isNewer("1.0.0", than: "0.9.9") == true)
        #expect(ReleaseChecker.isNewer("0.1.28.1", than: "0.1.28") == true)
        #expect(ReleaseChecker.isNewer("0.1.28.0", than: "0.1.28") == false)
        #expect(ReleaseChecker.isNewer("0.1.28", than: "0.1.28") == false)
        #expect(ReleaseChecker.isNewer("0.1.27", than: "0.1.28") == false)
    }

    @Test func bottomBarStylesShowIntegratedAndHideUpstreamCollapsible() {
        #expect(IOSBottomBarStyle.allCases == [.native, .appleMusicCollapsible, .appleMusicIntegrated, .safariCompact])
        #expect(IOSBottomBarStyle.visibleCases == [.native, .appleMusicIntegrated, .safariCompact])
        #expect(!IOSBottomBarStyle.visibleCases.contains(.appleMusicCollapsible))
        #expect(IOSBottomBarStyle(rawValue: "appleMusicIntegrated") == .appleMusicIntegrated)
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
