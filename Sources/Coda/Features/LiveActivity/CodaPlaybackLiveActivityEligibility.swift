enum CodaPlaybackLiveActivityEligibility: Equatable {
    case featureDisabled
    case noTrack
    case playbackStopped
    case eligible

    var isEligible: Bool {
        self == .eligible
    }

    var message: String {
        switch self {
        case .featureDisabled:
            return "Coda 内的“灵动岛进度圈”开关已关闭。"
        case .noTrack:
            return "等待有效曲目开始播放。"
        case .playbackStopped:
            return "音乐暂停或停止时会结束实时活动；开始播放后自动启动。"
        case .eligible:
            return "检测到正在播放，正在检查 iOS 实时活动权限并启动进度圈。"
        }
    }

    static func evaluate(featureEnabled: Bool, hasTrack: Bool, isPlaying: Bool) -> Self {
        guard featureEnabled else { return .featureDisabled }
        guard hasTrack else { return .noTrack }
        guard isPlaying else { return .playbackStopped }
        return .eligible
    }
}
