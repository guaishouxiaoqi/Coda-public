#if CODA_UI_TESTING
import Foundation

/// Deterministic, network-free Explore content for the iOS scroll-performance UI test.
@MainActor
final class ExploreScrollTestPlatform: PlatformExplore {
    nonisolated static let provider = MusicProvider(rawValue: "coda-scroll-test")!

    nonisolated let descriptor = PlatformDescriptor(
        provider: ExploreScrollTestPlatform.provider,
        name: "Scroll Test",
        shortName: "Test",
        palette: [0x457B9D, 0xA8DADC, 0x1D3557, 0xF1FAEE],
        endpoints: [:]
    )

    let exploreShelves: [ExploreShelf] = (1...10).map { index in
        ExploreShelf(title: "性能基线 \(index)", feed: .category(index), tier: .curated)
    }

    var hasSession: Bool { false }
    var activeUserID: String { "" }
    var sessionCredentials: [String: String] { [:] }
    var sessionProfile: PlatformProfile? { nil }

    func sessionUserID(among saved: [MusicAccount]) -> String { "" }
    func restoreSession(_ account: MusicAccount) throws {}
    func clearSession() throws {}

    func identify(credentials: [String: String], nickname: String, readsProfile: Bool) async throws -> PlatformProfile {
        throw MusicProviderError.unsupported
    }

    func acceptsImported(_ account: MusicAccount) -> Bool { false }

    func validity(of account: MusicAccount) async throws -> MusicAccountValidity {
        throw MusicProviderError.unsupported
    }

    func membership(of account: MusicAccount) async throws -> (MusicMembership, PlatformProfile?) {
        throw MusicProviderError.unsupported
    }

    func explorePage(_ feed: ExploreFeed, cursor: ExploreCursor) async throws -> ExplorePage {
        let category = Int(feed.category ?? "") ?? 0
        let baseID = 900_000 + category * 100
        let playlists = (0..<18).map { index in
            PlaylistSummary(
                id: baseID + index,
                name: "基准歌单 \(category)-\(index + 1)",
                coverURL: nil,
                playCount: (index + 1) * 12_000,
                trackCount: 24
            )
        }
        return ExplorePage(playlists: playlists, next: nil)
    }
}
#endif
