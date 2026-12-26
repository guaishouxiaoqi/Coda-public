#if CODA_UI_TESTING
import Foundation

/// Deterministic, network-free Home content for the iOS scroll-performance UI test.
@MainActor
final class HomeScrollTestPlatform: PlatformHomeFeed {
    nonisolated static let provider = MusicProvider(rawValue: "coda-home-scroll-test")!
    nonisolated static let slots = (1...8).map { HomeDiscoverySlot("scroll-performance-\($0)") }

    nonisolated let descriptor: PlatformDescriptor = {
        var descriptor = PlatformDescriptor(
            provider: HomeScrollTestPlatform.provider,
            name: "Home Scroll Test",
            shortName: "Test",
            palette: [0x457B9D, 0xA8DADC, 0x1D3557, 0xF1FAEE],
            endpoints: [:]
        )
        descriptor.homeModules = HomeScrollTestPlatform.slots.map { HomeModule.discovery($0) }
        descriptor.homeFeed = HomeScrollTestPlatform.slots.enumerated().map { index, slot in
            HomeFeedBlock(slot: slot, title: "首页性能区块 \(index + 1)", layout: .playlists)
        }
        return descriptor
    }()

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

    func homeFeed() async throws -> [HomeDiscoverySlot: HomeDiscoveryContent] {
        Dictionary(uniqueKeysWithValues: Self.slots.enumerated().map { shelf, slot in
            let playlists = (0..<18).map { index in
                PlaylistSummary(
                    id: 950_000 + shelf * 100 + index,
                    name: "固定首页歌单 \(shelf + 1)-\(index + 1)",
                    coverURL: nil,
                    playCount: (index + 1) * 12_000,
                    trackCount: 24
                )
            }
            return (slot, .playlists(playlists))
        })
    }
}
#endif
