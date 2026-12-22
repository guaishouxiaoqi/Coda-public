import Foundation

enum CodaURLRoute {
    static func opensNowPlaying(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "coda" else { return false }
        let host = (url.host ?? "").lowercased()
        return host == "nowplaying" || host == "player"
    }
}

@MainActor
public enum CodaURLRouter {
    /// Open the player for supported Now Playing links, but only when a track is active.
    public static func handle(_ url: URL) {
        guard CodaURLRoute.opensNowPlaying(url) else { return }
        let player = PlayerService.shared
        guard player.hasCurrentTrack else { return }
        player.showNowPlaying = true
    }
}
