import Foundation

/// Cleanup-only hook for playback Live Activities. This build never
/// requests an activity (playback progress is foreground-only via the
/// Dynamic Island ring); this type exists solely to end any activity a
/// previous build may have left behind.
///
/// The real `Activity<CodaPlaybackActivityAttributes>` enumeration must
/// live in the app target (`CodaIOSApp.swift`), because that attributes
/// type is compiled into the app and widget targets from
/// `ios/Shared/` — it is not part of CodaCore, so CodaCore (and macOS
/// `swift test`) cannot name it. The app target registers the actual
/// cleanup closure at launch; CodaCore callers only invoke this hook.
@MainActor
public enum PlaybackLiveActivityCleanup {
    /// Registered by the app target at launch; nil (no-op) elsewhere.
    public static var onCleanupRequested: (() -> Void)?

    /// Ends every existing activity immediately; never creates one.
    public static func endAllNow() {
        onCleanupRequested?()
    }
}
