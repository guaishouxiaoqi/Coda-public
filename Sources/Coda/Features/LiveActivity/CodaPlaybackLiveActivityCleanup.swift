import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Cleanup-only holder for playback Live Activities. This build never
/// requests an activity (playback progress is foreground-only via the
/// Dynamic Island ring); this type exists solely to end any activity a
/// previous build may have left behind.
@available(iOS 16.2, *)
@MainActor
public final class CodaPlaybackLiveActivityManager {
    public static let shared = CodaPlaybackLiveActivityManager()
    private init() {}

    /// Ends every existing activity immediately; never creates one.
    public func endAll() {
        let existing = Activity<CodaPlaybackActivityAttributes>.activities
        guard !existing.isEmpty else { return }
        Task {
            for activity in existing {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#endif
