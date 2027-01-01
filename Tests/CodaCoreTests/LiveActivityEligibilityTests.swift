import Testing
@testable import CodaCore

@Suite("Foreground playback progress ring eligibility")
struct LiveActivityEligibilityTests {
    @Test func playingTrackQualifiesOnlyInActiveForeground() {
        #expect(CodaPlaybackProgressRingEligibility.evaluate(
            featureEnabled: true,
            hasTrack: true,
            isPlaying: true,
            isAppActive: true
        ) == .eligible)
    }

    @Test func backgroundPlaybackDoesNotQualify() {
        #expect(CodaPlaybackProgressRingEligibility.evaluate(
            featureEnabled: true,
            hasTrack: true,
            isPlaying: true,
            isAppActive: false
        ) == .appInactive)
    }

    @Test func pausedOrStoppedPlaybackDoesNotQualify() {
        #expect(CodaPlaybackProgressRingEligibility.evaluate(
            featureEnabled: true,
            hasTrack: true,
            isPlaying: false,
            isAppActive: true
        ) == .playbackStopped)
    }

    @Test func toggleOffAlwaysBlocksRing() {
        #expect(CodaPlaybackProgressRingEligibility.evaluate(
            featureEnabled: false,
            hasTrack: true,
            isPlaying: true,
            isAppActive: true
        ) == .featureDisabled)
    }

    @Test func missingTrackCannotProduceProgress() {
        #expect(CodaPlaybackProgressRingEligibility.evaluate(
            featureEnabled: true,
            hasTrack: false,
            isPlaying: true,
            isAppActive: true
        ) == .noTrack)
    }
}
