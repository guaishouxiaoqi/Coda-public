#if os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

@available(iOSApplicationExtension 16.1, *)
@main
struct CodaLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        CodaPlaybackLiveActivityWidget()
    }
}

@available(iOSApplicationExtension 16.1, *)
struct CodaPlaybackLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CodaPlaybackActivityAttributes.self) { context in
            HStack(spacing: 12) {
                playbackProgressRing(context.state, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text("正在播放")
                        .font(.headline)
                    Text("播放进度")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .activityBackgroundTint(Color.black.opacity(0.88))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.note")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    playbackProgressRing(context.state, size: 26)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.isPlaying ? "正在播放 · 进度" : "播放已暂停 · 进度")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "music.note")
                    .foregroundStyle(.white)
            } compactTrailing: {
                playbackProgressRing(context.state, size: 17)
            } minimal: {
                playbackProgressRing(context.state, size: 17)
            }
            .keylineTint(.pink)
        }
    }

    @ViewBuilder
    private func playbackProgressRing(
        _ state: CodaPlaybackActivityAttributes.ContentState,
        size: CGFloat
    ) -> some View {
        if state.isPlaying, let interval = state.timerInterval {
            ProgressView(timerInterval: interval, countsDown: false)
                .progressViewStyle(CodaRainbowProgressRingStyle(lineWidth: size < 20 ? 2 : 2.5))
                .frame(width: size, height: size)
                .accessibilityLabel("播放进度")
        } else {
            ProgressView(value: state.progressFraction)
                .progressViewStyle(CodaRainbowProgressRingStyle(lineWidth: size < 20 ? 2 : 2.5))
                .frame(width: size, height: size)
                .accessibilityLabel("播放进度")
        }
    }
}

@available(iOSApplicationExtension 16.1, *)
private struct CodaRainbowProgressRingStyle: ProgressViewStyle {
    var lineWidth: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let fraction = min(max(configuration.fractionCompleted ?? 0, 0), 1)
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    AngularGradient(
                        colors: [.pink, .orange, .yellow, .green, .cyan, .blue, .purple, .pink],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
        }
        .rotationEffect(.degrees(-90))
    }
}
#endif
