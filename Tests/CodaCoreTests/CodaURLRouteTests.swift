import Foundation
import Testing
@testable import CodaCore

@Suite("Coda URL routes")
struct CodaURLRouteTests {
    @Test(arguments: [
        "coda://nowplaying",
        "coda://player",
        "CoDa://NoWPlAyInG",
        "CODA://PLAYER?source=lockscreen",
    ])
    func acceptsSupportedNowPlayingURLs(_ value: String) {
        #expect(CodaURLRoute.opensNowPlaying(URL(string: value)!))
    }

    @Test(arguments: [
        "https://nowplaying",
        "coda://playlist",
        "other://player",
        "coda:/player",
        "coda://",
    ])
    func rejectsOtherURLs(_ value: String) {
        #expect(!CodaURLRoute.opensNowPlaying(URL(string: value)!))
    }
}
