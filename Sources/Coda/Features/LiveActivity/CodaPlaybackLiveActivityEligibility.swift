enum CodaPlaybackProgressRingEligibility: Equatable {
    case featureDisabled
    case appInactive
    case noTrack
    case playbackStopped
    case eligible

    var isEligible: Bool {
        self == .eligible
    }

    static func evaluate(
        featureEnabled: Bool,
        hasTrack: Bool,
        isPlaying: Bool,
        isAppActive: Bool
    ) -> Self {
        guard featureEnabled else { return .featureDisabled }
        guard isAppActive else { return .appInactive }
        guard hasTrack else { return .noTrack }
        guard isPlaying else { return .playbackStopped }
        return .eligible
    }
}
