import Foundation
import Testing
@testable import CodaCore

@Suite("Song comments panel store policy")
struct SongCommentsPanelPolicyTests {
    @Test func missingStoreIsCreatedForCurrentTrack() {
        #expect(SongCommentsPanelPolicy.needsStore(existingTrackID: nil, currentTrackID: 42))
    }

    @Test func staleStoreFromClosedPlayerIsReplacedAfterTrackChange() {
        // The reported path: comments open -> player closed -> track switched
        // from the mini player -> player reopened on the comments panel.
        // The surviving store belongs to the previous track and must be rebuilt.
        #expect(SongCommentsPanelPolicy.needsStore(existingTrackID: 1, currentTrackID: 2))
    }

    @Test func currentTrackStoreIsReusedWithoutReloading() {
        #expect(!SongCommentsPanelPolicy.needsStore(existingTrackID: 42, currentTrackID: 42))
    }

    @Test func noCurrentTrackNeverCreatesStore() {
        #expect(!SongCommentsPanelPolicy.needsStore(existingTrackID: nil, currentTrackID: nil))
        #expect(!SongCommentsPanelPolicy.needsStore(existingTrackID: 42, currentTrackID: nil))
    }
}
