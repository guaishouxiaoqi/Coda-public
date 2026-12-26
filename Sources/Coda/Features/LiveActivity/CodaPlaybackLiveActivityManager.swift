#if os(iOS)
import ActivityKit
import Foundation

@available(iOS 16.1, *)
@MainActor
final class CodaPlaybackLiveActivityManager {
    static let shared = CodaPlaybackLiveActivityManager()

    private var activity: Activity<CodaPlaybackActivityAttributes>?
    private var lastState: CodaPlaybackActivityAttributes.ContentState?
    private var lastTrackID: String?
    private var retryAfter = Date.distantPast

    private init() {}

    func sync(
        eligible: Bool,
        trackID: String?,
        progress: TimeInterval,
        duration: TimeInterval,
        isPlaying: Bool
    ) async {
        guard eligible,
              let trackID,
              duration.isFinite,
              duration > 0 else {
            await end()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let now = Date()
        let safeProgress = min(max(progress.isFinite ? progress : 0, 0), duration)
        let state = CodaPlaybackActivityAttributes.ContentState(
            progress: safeProgress,
            duration: duration,
            isPlaying: isPlaying,
            updatedAt: now
        )

        if let activity, activity.activityState == .active {
            guard shouldPublish(state, trackID: trackID, now: now) else { return }
            await update(activity, state: state)
            lastState = state
            lastTrackID = trackID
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
        } catch {
            retryAfter = now.addingTimeInterval(30)
        }
    }

    func end() async {
        if let activity {
            await finish(activity)
        }
        self.activity = nil
        lastState = nil
        lastTrackID = nil

        for existing in Activity<CodaPlaybackActivityAttributes>.activities {
            await finish(existing)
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
