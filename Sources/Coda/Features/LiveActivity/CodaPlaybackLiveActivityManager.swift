#if os(iOS)
import ActivityKit
import Combine
import Foundation

@available(iOS 16.1, *)
@MainActor
final class CodaPlaybackLiveActivityManager: ObservableObject {
    enum Diagnostic: Equatable {
        case eligibility(CodaPlaybackLiveActivityEligibility)
        case invalidDuration
        case systemAuthorizationDisabled
        case requesting
        case accepted
        case active
        case ended
        case requestFailed(domain: String, code: Int, message: String)

        var message: String {
            switch self {
            case let .eligibility(result):
                return result.message
            case .invalidDuration:
                return "当前曲目没有有效时长，无法计算进度。"
            case .systemAuthorizationDisabled:
                return "iOS 已关闭实时活动。前往“设置 > Apps > Coda > Live Activities”，开启“Allow Live Activities / 允许实时活动”。"
            case .requesting:
                return "正在向 ActivityKit 请求实时活动…"
            case .accepted:
                return "ActivityKit 已接受请求，活动正在等待启动。"
            case .active:
                return "ActivityKit 已确认活动处于 Active；灵动岛的位置与样式由 iOS 决定。"
            case .ended:
                return "实时活动已结束；播放恢复后会自动重新启动。"
            case let .requestFailed(domain, code, message):
                return "ActivityKit 请求失败（\(domain) · \(code)）：\(message)"
            }
        }

        var symbolName: String {
            switch self {
            case .active:
                return "checkmark.circle.fill"
            case .requesting, .accepted:
                return "hourglass"
            case .systemAuthorizationDisabled, .requestFailed:
                return "exclamationmark.triangle.fill"
            default:
                return "info.circle"
            }
        }

        var requiresAction: Bool {
            switch self {
            case .systemAuthorizationDisabled, .requestFailed:
                return true
            default:
                return false
            }
        }
    }

    static let shared = CodaPlaybackLiveActivityManager()

    @Published private(set) var diagnostic: Diagnostic = .eligibility(.noTrack)

    private var activity: Activity<CodaPlaybackActivityAttributes>?
    private var lastState: CodaPlaybackActivityAttributes.ContentState?
    private var lastTrackID: String?
    private var retryAfter = Date.distantPast

    private init() {}

    func sync(
        eligibility: CodaPlaybackLiveActivityEligibility,
        trackID: String?,
        progress: TimeInterval,
        duration: TimeInterval,
        isPlaying: Bool
    ) async {
        guard case .eligible = eligibility else {
            await end(diagnostic: .eligibility(eligibility))
            return
        }
        guard let trackID else {
            await end(diagnostic: .eligibility(.noTrack))
            return
        }
        guard duration.isFinite, duration > 0 else {
            await end(diagnostic: .invalidDuration)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            diagnostic = .systemAuthorizationDisabled
            return
        }

        let now = Date()
        let safeProgress = min(max(progress.isFinite ? progress : 0, 0), duration)
        let state = CodaPlaybackActivityAttributes.ContentState(
            progress: safeProgress,
            duration: duration,
            isPlaying: isPlaying,
            updatedAt: now
        )

        if let activity, activity.activityState == .active {
            guard shouldPublish(state, trackID: trackID, now: now) else {
                diagnostic = .active
                return
            }
            diagnostic = .requesting
            await update(activity, state: state)
            lastState = state
            lastTrackID = trackID
            diagnostic = .active
            return
        }

        if let activity {
            await finish(activity)
        }
        self.activity = nil
        lastState = nil

        // A Live Activity may outlive the app process. Remove stale Coda instances before
        // requesting one so relaunches or repeated presentations never leave duplicates.
        for existing in Activity<CodaPlaybackActivityAttributes>.activities {
            await finish(existing)
        }

        guard now >= retryAfter else { return }
        diagnostic = .requesting
        do {
            let attributes = CodaPlaybackActivityAttributes()
            if #available(iOS 17.0, *) {
                let content = ActivityContent(state: state, staleDate: nil)
                activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            } else {
                activity = try Activity.request(attributes: attributes, contentState: state, pushType: nil)
            }
            lastState = state
            lastTrackID = trackID
            retryAfter = .distantPast
            diagnostic = activity?.activityState == .active ? .active : .accepted
        } catch {
            retryAfter = now.addingTimeInterval(30)
            let nsError = error as NSError
            diagnostic = .requestFailed(
                domain: nsError.domain,
                code: nsError.code,
                message: nsError.localizedDescription
            )
        }
    }

    func end(diagnostic requestedDiagnostic: Diagnostic? = nil) async {
        let previousDiagnostic = diagnostic
        if let activity {
            await finish(activity)
        }
        self.activity = nil
        lastState = nil
        lastTrackID = nil

        for existing in Activity<CodaPlaybackActivityAttributes>.activities {
            await finish(existing)
        }

        if let requestedDiagnostic {
            diagnostic = requestedDiagnostic
        } else if previousDiagnostic == .active || previousDiagnostic == .accepted || previousDiagnostic == .requesting {
            diagnostic = .ended
        }
    }

    private func shouldPublish(
        _ state: CodaPlaybackActivityAttributes.ContentState,
        trackID: String,
        now: Date
    ) -> Bool {
        guard let previous = lastState else { return true }
        guard trackID == lastTrackID,
              state.isPlaying == previous.isPlaying,
              abs(state.duration - previous.duration) < 0.5 else { return true }

        let expectedProgress = previous.progress
            + (previous.isPlaying ? now.timeIntervalSince(previous.updatedAt) : 0)
        // Ordinary clock ticks are rendered by the timer-backed ProgressView. Publish only
        // when a seek/jump moves the engine away from that timeline by at least 1.5 seconds.
        return abs(state.progress - expectedProgress) >= 1.5
    }

    private func update(
        _ activity: Activity<CodaPlaybackActivityAttributes>,
        state: CodaPlaybackActivityAttributes.ContentState
    ) async {
        if #available(iOS 17.0, *) {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        } else {
            await activity.update(using: state)
        }
    }

    private func finish(_ activity: Activity<CodaPlaybackActivityAttributes>) async {
        if #available(iOS 17.0, *) {
            await activity.end(nil, dismissalPolicy: .immediate)
        } else {
            await activity.end(using: nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
