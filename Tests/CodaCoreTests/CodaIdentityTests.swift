import Foundation
import Testing
@testable import CodaCore

@Suite("Coda product isolation")
struct CodaIdentityTests {
    @Test func releasesAndDevelopmentHaveSeparateNamespaces() {
        #expect(CodaIdentity.releaseRepository == "guaishouxiaoqi/Coda-public")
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
        let url = try #require(URL(string: "https://api.github.com/repos/guaishouxiaoqi/Coda-public/releases/latest"))
        let response = try #require(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil))
        #expect(throws: ReleaseChecker.UpdateError.self) {
            try ReleaseChecker.parseLatest(data: Data(), response: response)
        }
    }

    @Test func newReleaseUsesCodaAsset() throws {
        let url = try #require(URL(string: "https://api.github.com/repos/guaishouxiaoqi/Coda-public/releases/latest"))
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let payload = Data(#"{"tag_name":"v0.1.9","html_url":"https://github.com/guaishouxiaoqi/Coda-public/releases/tag/v0.1.9","assets":[{"name":"Coda-iOS-0.1.9.ipa","browser_download_url":"https://github.com/guaishouxiaoqi/Coda-public/releases/download/v0.1.9/Coda-iOS-0.1.9.ipa"}]}"#.utf8)
        let release = try ReleaseChecker.parseLatest(data: payload, response: response)
        #expect(release.version == "0.1.9")
        #expect(release.ipaURL?.lastPathComponent == "Coda-iOS-0.1.9.ipa")
    }
    @MainActor @Test func loginTransferRejectsOtherProductBeforeCredentialAccess() throws {
        let account = MusicAccount(id: "netease:42", provider: .netease, userID: "42",
                                   nickname: "Fixture", credentials: ["MUSIC_U": "synthetic"])
        let encoder = JSONEncoder()
        let old = MusicAccountManager.LoginTransfer(format: "kumone-login", version: 1, accounts: [account])
        let text = String(decoding: try encoder.encode(old), as: UTF8.self)
        #expect(throws: (any Error).self) { try MusicAccountManager.decodeLoginTransfer(text) }
        let current = MusicAccountManager.LoginTransfer(format: "coda-login", version: 1, accounts: [account])
        let exported = String(decoding: try encoder.encode(current), as: UTF8.self)
        let accepted = try MusicAccountManager.decodeLoginTransfer(exported)
        #expect(accepted.accounts.first?.id == "netease:42")
        #expect(try MusicAccountManager.decodeLoginTransfer("\u{feff}" + exported).accounts.first?.credentials["MUSIC_U"] == "synthetic")

        let unsupportedVersion = MusicAccountManager.LoginTransfer(format: "coda-login", version: 2, accounts: [account])
        #expect(throws: (any Error).self) {
            try MusicAccountManager.decodeLoginTransfer(String(decoding: try encoder.encode(unsupportedVersion), as: UTF8.self))
        }
        #expect(throws: (any Error).self) { try MusicAccountManager.decodeLoginTransfer("not JSON") }
    }

    @MainActor @Test func unavailablePluginCanPreserveImportedCredentials() {
        let provider = MusicProvider(rawValue: "kuwo")!
        let unavailable = UnavailablePlatform(provider: provider)
        let account = MusicAccount(id: "kuwo:42", provider: provider, userID: "42",
                                   nickname: "Fixture", credentials: ["token": "synthetic"])
        #expect(unavailable.acceptsImported(account))
        #expect(!unavailable.acceptsImported(MusicAccount(id: "kuwo:42", provider: provider, userID: "42",
                                                          nickname: "Fixture", credentials: [:])))
        #expect(!unavailable.acceptsImported(MusicAccount(id: "kuwo:7", provider: provider, userID: "42",
                                                          nickname: "Fixture", credentials: ["token": "synthetic"])))
    }

    @MainActor @Test func legacyTransferForUninstalledPluginPassesWholeValidation() throws {
        let text = #"{"format":"coda-login","version":1,"accounts":[{"id":"test-uninstalled:42","provider":"test-uninstalled","userID":"42","nickname":"Fixture","credentials":{"token":"synthetic"}}]}"#
        let transfer = try MusicAccountManager.decodeLoginTransfer(text)
        try MusicAccountManager.validateLoginTransfer(transfer)
        #expect(transfer.accounts.first?.credentials["token"] == "synthetic")
        let duplicate = MusicAccountManager.LoginTransfer(format: "coda-login", version: 1,
                                                           accounts: transfer.accounts + transfer.accounts)
        #expect(throws: (any Error).self) { try MusicAccountManager.validateLoginTransfer(duplicate) }
    }
}
