import SwiftUI
#if os(iOS)
import UIKit

/// Apple Music–style integrated bottom bar (separate alternative style; the
/// capsule + library-circle layout stays untouched):
/// - **Expanded** (idle / scrolling up):
///   - Upper row: full-width frosted mini-player capsule
///     (`Cover + Title/Artist + Prev / Play-Pause / Next`).
///   - Lower row: one integrated capsule with four tabs —
///     `主页 / 广播 / 资料库 / 搜索` (Search at the far right, label `资料库`).
///     Routes reuse the existing tabs: 主页→home(推荐), 广播→search page (探索内容 in this build),
///     资料库→library(音乐库), 搜索→search.
/// - **Scrolling down → Collapsed** (single continuous spring morph):
///   - Left circular 主页 orb, center mini-player capsule, right circular 搜索 orb.
///   - Tapping an orb expands the bar back (and navigates).
/// - Scroll state comes from the shared `SafariBarScrollController`.
struct AppleMusicIntegratedTabBar: View {
    @Binding var selectedTab: IOSTab
    var onReselect: (IOSTab) -> Void
    var onOpenSearch: () -> Void
    var transitionNamespace: Namespace.ID

    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var scrollController = SafariBarScrollController.shared
    @ObservedObject private var prefs = BottomBarPreferences.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var dragOffsetX: CGFloat = 0
    @State private var swipeBadge: String?
    @State private var selectedItem: IntegratedTab = .home
    @Namespace private var tabPillNamespace

    private enum IntegratedTab: String, CaseIterable, Hashable {
        case home, radio, library, search

        var tab: IOSTab {
            switch self {
            case .home: return .home
            case .radio: return .search
            case .library: return .library
            case .search: return .search
            }
        }

        var title: String {
            switch self {
            case .home: return "主页"
            case .radio: return "广播"
            case .library: return "资料库"
            case .search: return "搜索"
            }
        }

        var accessibilityID: String {
            "bottomTab.\(rawValue)"
        }

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .radio: return "dot.radiowaves.left.and.right"
            case .library: return "music.note.list"
            case .search: return "magnifyingglass"
            }
        }

        var inactiveIcon: String {
            switch self {
            case .home: return "house"
            case .radio: return "dot.radiowaves.left.and.right"
            case .library: return "music.note.list"
            case .search: return "magnifyingglass"
            }
        }
    }

    private var activeItem: IntegratedTab {
        switch selectedTab {
        case .home: return .home
        case .library: return .library
        case .search: return selectedItem == .radio ? .radio : .search
        }
    }

    private var isCollapsed: Bool {
        prefs.safariBarScrollCollapseEnabled && scrollController.isCollapsed
    }

    private var morphAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.18)
            : .spring(response: 0.44, dampingFraction: 0.84, blendDuration: 0.12)
    }

    // Geometry matching the integrated reference proportions.
    private let expandedTabHeight: CGFloat = 56
    private let expandedMiniHeight: CGFloat = 52
    private let expandedRowGap: CGFloat = 10
    private let collapsedRowHeight: CGFloat = 50
    private let sideGap: CGFloat = 10
    private let horizontalMargin: CGFloat = 14

    private var totalContainerHeight: CGFloat {
        expandedTabHeight + expandedRowGap + expandedMiniHeight
    }

    var body: some View {
        VStack(spacing: 8) {
            if let swipeBadge {
                Text(swipeBadge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.76), in: Capsule())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            GeometryReader { geo in
                let totalWidth = max(240, geo.size.width)
                let orbDiameter: CGFloat = collapsedRowHeight
                let miniCollapsedWidth = max(140, totalWidth - orbDiameter * 2 - sideGap * 2)
                let miniWidth: CGFloat = isCollapsed ? miniCollapsedWidth : totalWidth
                let miniHeight: CGFloat = isCollapsed ? collapsedRowHeight : expandedMiniHeight
                // Expanded: mini player directly above the tab row.
                // Collapsed: mini player drops into the center slot.
                let miniOffsetY: CGFloat = isCollapsed ? 0 : -(expandedTabHeight + expandedRowGap)
                let tabRowHeight: CGFloat = isCollapsed ? collapsedRowHeight : expandedTabHeight

                ZStack(alignment: .bottom) {
                    if isCollapsed {
                        HStack(alignment: .bottom, spacing: sideGap) {
                            collapsedOrb(.home, diameter: orbDiameter)
                                .zIndex(3)
                            Spacer(minLength: 0)
                            collapsedOrb(.search, diameter: orbDiameter)
                                .zIndex(3)
                        }
                        .frame(width: totalWidth, height: tabRowHeight, alignment: .bottom)
                    } else {
                        integratedTabCapsule(height: tabRowHeight)
                            .frame(width: totalWidth, height: tabRowHeight, alignment: .bottom)
                            .zIndex(3)
                    }

                    // Continuous floating mini-player capsule, strictly sized so
                    // expanding/collapsing never blocks the side orbs' hit areas.
                    continuousMiniPlayer(width: miniWidth, height: miniHeight)
                        .offset(x: dragOffsetX * 0.24, y: miniOffsetY)
                        .zIndex(2)
                }
                .frame(width: totalWidth, height: totalContainerHeight, alignment: .bottom)
            }
            .frame(height: totalContainerHeight)
        }
        .padding(.horizontal, horizontalMargin)
        .animation(morphAnimation, value: isCollapsed)
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: swipeBadge)
        .onAppear {
            syncSelectedItem(with: selectedTab)
        }
        .onChange(of: selectedTab) { _ in
            syncSelectedItem(with: selectedTab)
            scrollController.expand()
        }
    }

    // MARK: - 1. Integrated Four-Tab Capsule (主页 / 广播 / 资料库 / 搜索)

    private func integratedTabCapsule(height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(IntegratedTab.allCases, id: \.self) { item in
                let isSelected = item == activeItem
                Button {
                    select(item)
                } label: {
                    VStack(spacing: 2.5) {
                        Image(systemName: isSelected ? item.icon : item.inactiveIcon)
                            .font(.system(size: 19, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? Theme.accent : .primary.opacity(0.84))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08))
                                .padding(4)
                                .matchedGeometryEffect(id: "amIntegratedPill", in: tabPillNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityIdentifier(item.accessibilityID)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(height: height)
        .modifier(FloatingGlassSurface(shape: Capsule(), interactive: true))
        .blocksTouchPassThrough(in: Capsule())
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.30 : 0.09), radius: 12, y: 5)
    }

    // MARK: - 2. Collapsed Side Orbs (left 主页 / right 搜索)

    private func collapsedOrb(_ item: IntegratedTab, diameter: CGFloat) -> some View {
        let isSelected = item == activeItem
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            scrollController.expand()
            select(item)
        } label: {
            Image(systemName: isSelected ? item.icon : item.inactiveIcon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.accent : .primary.opacity(0.86))
                .frame(width: diameter, height: diameter)
                .modifier(FloatingGlassSurface(shape: Circle(), interactive: true))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.30 : 0.09), radius: 10, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .blocksTouchPassThrough(in: Circle())
        .accessibilityLabel(item.title)
        .accessibilityIdentifier(item.accessibilityID)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 3. Continuous Descending & Narrowing Mini-Player Capsule

    private func continuousMiniPlayer(width: CGFloat, height: CGFloat) -> some View {
        let thumbSize: CGFloat = isCollapsed ? 32 : 36
        let thumbRadius: CGFloat = isCollapsed ? 8 : 9

        return HStack(spacing: isCollapsed ? 8 : 10) {
            coverThumb(size: thumbSize, cornerRadius: thumbRadius)

            BottomBarLiveTrackLabels(
                title: player.currentTrack?.name ?? "未在播放",
                fallbackSubtitle: player.currentTrack?.artistNames ?? "点击挑选歌曲开始播放",
                showsSubtitleWhenNoLyric: true,
                liveLyricsEnabled: prefs.enhancedFeaturesEnabled && prefs.appleMusicBarLiveLyricsEnabled && player.hasCurrentTrack,
                marqueeEnabled: prefs.titleMarqueeEnabled && !prefs.lowPowerMode && player.hasCurrentTrack && !player.showNowPlaying && scenePhase == .active,
                marqueePrefix: "amIntegratedBar",
                trackID: player.currentTrack?.id ?? 0,
                lyrics: player.lyrics,
                spacing: 1.5,
                titleFont: .subheadline.weight(.semibold),
                subtitleFont: .caption,
                titleColor: .primary,
                fallbackSubtitleColor: .secondary,
                lyricColor: prefs.resolvedLiveLyricColor(fallbackPrimary: Theme.accent)
            )

            HStack(spacing: isCollapsed ? 0 : 2) {
                transportButton("backward.fill", label: "上一首") { player.previous() }
                    .frame(width: isCollapsed ? 0 : 34, height: 34)
                    .opacity(isCollapsed ? 0 : 1)
                    .scaleEffect(isCollapsed ? 0.5 : 1)
                    .clipped()
                    .allowsHitTesting(!isCollapsed)

                transportButton(
                    player.isPlaying ? "pause.fill" : "play.fill",
                    label: player.isPlaying ? "暂停" : "播放"
                ) {
                    player.togglePlayPause()
                }
                .frame(width: 34, height: 34)

                transportButton("forward.fill", label: "下一首") { player.next() }
                    .frame(width: isCollapsed ? 0 : 34, height: 34)
                    .opacity(isCollapsed ? 0 : 1)
                    .scaleEffect(isCollapsed ? 0.5 : 1)
                    .clipped()
                    .allowsHitTesting(!isCollapsed)
            }
        }
        .padding(.leading, isCollapsed ? 9 : 10)
        .padding(.trailing, isCollapsed ? 8 : 10)
        .frame(width: width, height: height)
        .modifier(FloatingGlassSurface(shape: Capsule(), interactive: true))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.34 : 0.10), radius: 14, y: 6)
        .contentShape(Capsule())
        .onTapGesture { openNowPlaying() }
        .simultaneousGesture(miniPlayerGesture)
        .blocksTouchPassThrough(in: Capsule())
        .nowPlayingTransitionSource(in: transitionNamespace)
    }

    // MARK: - Subviews & Gestures

    private func coverThumb(size: CGFloat, cornerRadius: CGFloat) -> some View {
        Group {
            if let raw = player.currentTrack?.album.picUrl,
               let url = raw.resizedImageURL(120) {
                CachedAsyncImage(url: url, animated: false) {
                    coverFallback
                }
            } else {
                coverFallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var coverFallback: some View {
        ZStack {
            Color.primary.opacity(0.10)
            Image(systemName: "music.note")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func transportButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!player.hasCurrentTrack)
        .accessibilityLabel(label)
    }

    private var miniPlayerGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) > abs(dy) {
                    dragOffsetX = max(-72, min(72, dx))
                }
            }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                let predictedY = value.predictedEndTranslation.height
                withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                    dragOffsetX = 0
                }

                if (dy < -24 || predictedY < -64) && abs(dy) > abs(dx) * 0.85 {
                    openNowPlaying()
                    return
                }

                guard player.hasCurrentTrack, abs(dx) >= 42, abs(dx) > abs(dy) else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                if dx < 0 {
                    player.next()
                    flashBadge("下一首")
                } else {
                    player.previous()
                    flashBadge("上一首")
                }
            }
    }

    private func select(_ item: IntegratedTab) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        scrollController.expand()
        selectedItem = item
        if selectedTab == item.tab {
            onReselect(item.tab)
        } else {
            selectedTab = item.tab
            if item == .search { onOpenSearch() }
        }
    }

    private func syncSelectedItem(with tab: IOSTab) {
        switch tab {
        case .home:
            if selectedItem != .home { selectedItem = .home }
        case .library:
            if selectedItem != .library { selectedItem = .library }
        case .search:
            if selectedItem != .radio && selectedItem != .search {
                selectedItem = .search
            }
        }
    }

    private func openNowPlaying() {
        guard player.hasCurrentTrack else { return }
        if #available(iOS 18.0, *) {
            player.showNowPlaying = true
        } else {
            withAnimation(NowPlayingPresentationMetrics.presentationAnimation) {
                player.showNowPlaying = true
            }
        }
    }

    private func flashBadge(_ text: String) {
        swipeBadge = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if swipeBadge == text { swipeBadge = nil }
        }
    }
}
#endif
