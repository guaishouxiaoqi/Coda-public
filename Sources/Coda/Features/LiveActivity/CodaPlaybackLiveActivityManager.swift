#if os(iOS)
import ActivityKit
import Foundation

@available(iOS 16.1, *)
@MainActor
final class CodaPlaybackLiveActivityManager {
    static let shared = CodaPlaybackLiveActivityManager()

#if DEBUG
    var activeActivityCountForUITests: Int {
        Activity<CodaPlaybackActivityAttributes>.activities.reduce(0) { count, activity in
            switch activity.activityState {
            case .active, .pending, .stale:
                return count + 1
            case .ended, .dismissed:
                return count
            @unknown default:
                return count + 1
            }
        }
    }
#endif

    private init() {}

    /// Ends only activities created by earlier Coda builds; this manager never requests new activities.
    func end() async {
        for activity in Activity<CodaPlaybackActivityAttributes>.activities {
            if #available(iOS 17.0, *) {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                await activity.end(using: nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#endif
