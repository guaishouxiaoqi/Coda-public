#if os(iOS)
import Foundation

/// Public bridge for the thin iOS app shell; playback state remains in CodaCore.
@MainActor
public enum CodaNowPlayingLink {
    public static func open(_ url: URL) {
        guard url.scheme == "wow.caicai.coda", url.host == "now-playing" else { return }
        PlayerService.shared.showNowPlaying = true
    }
}
#endif
