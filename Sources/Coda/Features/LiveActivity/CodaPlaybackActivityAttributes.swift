#if os(iOS)
import ActivityKit
import Foundation

/// Minimal Live Activity state: the system UI shows progress only, not listening metadata.
@available(iOS 16.1, *)
struct CodaPlaybackActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var progress: TimeInterval
        var duration: TimeInterval
        var isPlaying: Bool
        var updatedAt: Date

        var progressFraction: Double {
            guard duration.isFinite, duration > 0, progress.isFinite else { return 0 }
            return min(max(progress / duration, 0), 1)
        }

        /// A timer-backed interval lets WidgetKit advance the ring without frequent ActivityKit writes.
        var timerInterval: ClosedRange<Date>? {
            guard isPlaying, duration.isFinite, duration > 0 else { return nil }
            let elapsed = min(max(progress.isFinite ? progress : 0, 0), duration)
            let start = updatedAt.addingTimeInterval(-elapsed)
            return start...(start.addingTimeInterval(duration))
        }
    }
}
#endif
