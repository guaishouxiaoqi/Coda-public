#if os(iOS)
import ActivityKit
import Foundation

@available(iOS 16.1, *)
public struct CodaNowPlayingAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let title: String
        public let artist: String
        public let album: String

        public init(title: String, artist: String, album: String) {
            self.title = title
            self.artist = artist
            self.album = album
        }
    }

    public init() {}

    public static let playerURL = URL(string: "wow.caicai.coda://now-playing")!
}
#endif
