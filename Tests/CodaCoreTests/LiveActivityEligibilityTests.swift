import Testing
@testable import CodaCore

@Suite("Live Activity playback eligibility")
struct LiveActivityEligibilityTests {
    @Test func playingTrackStartsRegardlessOfPresentationMode() {
        #expect(CodaPlaybackLiveActivityEligibility.evaluate(
            featureEnabled: true,
            hasTrack: true,
            isPlaying: true
        ) == .eligible)
    }

    @Test func pausedOrStoppedPlaybackDoesNotQualify() {
        #expect(CodaPlaybackLiveActivityEligibility.evaluate(
            featureEnabled: true,
            hasTrack: true,
            isPlaying: false
        ) == .playbackStopped)
    }

    @Test func toggleOffAlwaysBlocksActivity() {
        #expect(CodaPlaybackLiveActivityEligibility.evaluate(
            featureEnabled: false,
            hasTrack: true,
            isPlaying: true
        ) == .featureDisabled)
    }

    @Test func missingTrackCannotProduceProgress() {
        #expect(CodaPlaybackLiveActivityEligibility.evaluate(
            featureEnabled: true,
            hasTrack: false,
            isPlaying: true
        ) == .noTrack)
    }
}
