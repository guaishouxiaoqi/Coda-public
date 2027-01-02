import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// MARK: - Cue-Inspired Liquid Glass AI Assistant Sheet

struct CodaAIAssistantSheet: View {
    @ObservedObject private var service = CodaAIAssistantService.shared
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openDestination) private var openDestination
    @Environment(\.colorScheme) private var colorScheme

    @State private var inputText = ""
    @State private var showSettingsSheet = false
    @FocusState private var isInputFocused: Bool

    private var isDark: Bool { colorScheme == .dark }

    private var canvasBackground: Color {
        if isDark {
            return .black
        }
        #if os(iOS)
        return Color(uiColor: .systemBackground)
        #else
        return Color(nsColor: .windowBackgroundColor)
        #endif
    }

    private var userBubbleColor: Color {
        Color(red: 0.25, green: 0.49, blue: 0.90)
    }

    private var assistantBubbleColor: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.06)
    }

    private var placeholderColor: Color {
        isDark ? Color.white.opacity(0.58) : Color.black.opacity(0.46)
    }

    private var glassStrokeColors: [Color] {
        isDark
            ? [Color.white.opacity(0.28), Color.white.opacity(0.08)]
            : [Color.white.opacity(0.90), Color.black.opacity(0.10)]
    }

    private var glassTintFill: Color {
        isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.70)
    }

    private var statusDotColor: Color {
        switch service.backendPreference {
        case .offlineOnly:
            return Color(red: 0.34, green: 0.69, blue: 1.0)
        case .appleIntelligence:
            return service.appleAvailability.isAvailable
                ? .green
                : (service.appleAvailability == .modelNotReady ? .orange : .secondary)
        case .customBYOK:
            return service.connectionState.canCallRemote ? .green : .orange
        }
    }

    private var modeChipText: String {
        switch service.backendPreference {
        case .offlineOnly:
            return "离线秒答"
        case .appleIntelligence:
            return "Apple 端侧 · \(service.appleAvailability.badgeText)"
        case .customBYOK:
            return service.connectionState.canCallRemote ? "BYOK 在线" : "BYOK 未配置"
        }
    }

    var body: some View {
        ZStack {
            canvasBackground
                .ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if service.messages.isEmpty && !service.isAsking {
                            welcomeStateView
                                .frame(maxWidth: .infinity)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 14) {
                                ForEach(service.messages) { msg in
                                    messageRow(msg)
                                        .id(msg.id)
                                }
                                if service.isAsking {
                                    thinkingIndicator
                                        .id("thinking-indicator")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: service.messages.count) { _ in
                    scrollToBottom(proxy)
                }
                .onChange(of: service.isAsking) { _ in
                    scrollToBottom(proxy)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                floatingTopBar
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                floatingComposerBar
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            CodaAIAssistantSettingsSheet(
                service: service,
                settings: settings
            )
        }
        .onAppear {
            service.refreshAppleIntelligenceAvailability()
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 540, minHeight: 600, idealHeight: 680)
        #endif
    }

    // MARK: - Floating Liquid Glass Top Bar

    private var floatingTopBar: some View {
        VStack(spacing: 6) {
            ZStack {
                HStack(alignment: .center) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 40, height: 40)
                            .modifier(GlassChromeModifier(shape: Circle(), tint: glassTintFill, strokeColors: glassStrokeColors, isDark: isDark))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                    .accessibilityIdentifier("aiSheetCloseButton")

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                service.clearHistory()
                            }
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("新建对话")
                        .accessibilityIdentifier("aiNewChatButton")

                        Rectangle()
                            .fill(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10))
                            .frame(width: 0.75, height: 18)

                        Button {
                            openSettingsSheet()
                        } label: {
                            Image(systemName: showSettingsSheet ? "gearshape.fill" : "gearshape")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("自定义 AI API 与端侧状态")
                        .accessibilityIdentifier("aiSettingsButton")
                    }
                    .modifier(GlassChromeModifier(shape: Capsule(), tint: glassTintFill, strokeColors: glassStrokeColors, isDark: isDark))
                }

                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [userBubbleColor, Color.indigo.opacity(0.92)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 24, height: 24)
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    Text("Coda AI 助手")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .accessibilityIdentifier("aiAssistantTitle")
                }
                .padding(.leading, 7)
                .padding(.trailing, 13)
                .padding(.vertical, 7)
                .modifier(GlassChromeModifier(shape: Capsule(), tint: glassTintFill, strokeColors: glassStrokeColors, isDark: isDark))
            }

            Button {
                openSettingsSheet()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                    Text(modeChipText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isDark ? Color.white.opacity(0.80) : Color.black.opacity(0.72))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isDark ? Color.white.opacity(0.50) : Color.black.opacity(0.45))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .modifier(GlassChromeModifier(shape: Capsule(), tint: isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04), strokeColors: glassStrokeColors, isDark: isDark))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiModeChip")
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(
            LinearGradient(
                stops: [
                    .init(color: canvasBackground.opacity(0.92), location: 0.0),
                    .init(color: canvasBackground.opacity(0.72), location: 0.62),
                    .init(color: canvasBackground.opacity(0.0), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
    }

    // MARK: - Centered Welcome State & Unclipped Quick Question Cards

    private var welcomeStateView: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 36)

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [userBubbleColor, Color.indigo.opacity(0.88)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 58, height: 58)
                        .shadow(color: userBubbleColor.opacity(0.32), radius: 14, y: 4)
                    Image(systemName: "sparkles")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text("有什么可以帮到你？")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("aiWelcomeHeadline")

                Text(service.headerStatusText)
                    .font(.caption)
                    .foregroundStyle(isDark ? Color.white.opacity(0.65) : Color.black.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            if service.backendPreference == .appleIntelligence {
                CodaAIAppleAvailabilityCard(service: service, isDark: isDark)
            }

            quickQuestionGrid
        }
        .padding(.bottom, 20)
    }

    private var quickQuestionGrid: some View {
        let questions = CodaAIAssistantService.hotQuestions
        let columns = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            Text("快捷提问")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.50))
                .padding(.horizontal, 2)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(questions, id: \.self) { q in
                    Button {
                        askQuestion(q)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: quickQuestionIcon(for: q))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(userBubbleColor)
                            Text(q)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                        .padding(12)
                        .background(
                            isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.07), lineWidth: 0.75)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .accessibilityIdentifier("aiQuickQuestionGrid")
    }

    private func quickQuestionIcon(for question: String) -> String {
        if question.contains("空歌单") { return "eye.slash" }
        if question.contains("灵动岛") { return "circle.dashed" }
        if question.contains("底栏") { return "rectangle.bottomhalf.inset.filled" }
        if question.contains("Apple") { return "cpu" }
        if question.contains("更新") { return "arrow.down.circle" }
        if question.contains("背景") { return "photo" }
        return "sparkles"
    }

    // MARK: - Conversation Bubbles & Thinking Indicator

    @ViewBuilder
    private func messageRow(_ msg: CodaAIChatMessage) -> some View {
        if msg.isUser {
            HStack {
                Spacer(minLength: 52)
                Text(msg.text)
                    .font(.body)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(userBubbleColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Text(msg.text)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .lineSpacing(3)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(assistantBubbleColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .contextMenu {
                            Button {
                                copyToClipboard(msg.text)
                            } label: {
                                Label("复制回复", systemImage: "doc.on.doc")
                            }
                        }
                    Spacer(minLength: 36)
                }

                HStack(spacing: 8) {
                    Button {
                        copyToClipboard(msg.text)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isDark ? Color.white.opacity(0.62) : Color.black.opacity(0.54))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.04),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)

                    if msg.isOfflineFallback {
                        Text("离线知识库")
                            .font(.caption2)
                            .foregroundStyle(isDark ? Color.white.opacity(0.48) : Color.black.opacity(0.45))
                    }
                }
                .padding(.leading, 4)

                if !msg.actions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(msg.actions) { action in
                            Button {
                                perform(action)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: action.systemImage)
                                        .font(.caption.weight(.semibold))
                                    Text(action.label)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .opacity(0.75)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .foregroundStyle(isDark ? Color(red: 0.45, green: 0.72, blue: 1.0) : userBubbleColor)
                                .background(
                                    userBubbleColor.opacity(isDark ? 0.16 : 0.10),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(userBubbleColor.opacity(isDark ? 0.30 : 0.18), lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 2)
                }
            }
        }
    }

    private var thinkingIndicator: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [userBubbleColor, Color.indigo.opacity(0.90)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            }
            ProgressView()
                .controlSize(.small)
                .tint(isDark ? .white.opacity(0.85) : userBubbleColor)
            Text(service.activeStatusText)
                .font(.caption.weight(.medium))
                .foregroundStyle(isDark ? Color.white.opacity(0.75) : Color.black.opacity(0.65))
        }
        .padding(.vertical, 6)
        .padding(.leading, 2)
    }

    // MARK: - High-Contrast Floating Capsule Composer Bar

    private var floatingComposerBar: some View {
        let canSend = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !service.isAsking
        return HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Section("问答后端") {
                    ForEach(CodaAIBackendPreference.allCases) { backend in
                        Button {
                            service.backendPreference = backend
                            if backend == .appleIntelligence {
                                let status = service.refreshAppleIntelligenceAvailability()
                                ToastCenter.shared.show("端侧状态：\(status.badgeText)")
                            }
                        } label: {
                            Label(
                                backend.displayName,
                                systemImage: service.backendPreference == backend ? "checkmark" : "circle"
                            )
                        }
                    }
                }
                if !service.customProfiles.isEmpty {
                    Section("自定义 API") {
                        ForEach(service.customProfiles) { profile in
                            Button {
                                service.selectProfile(profile.id)
                                ToastCenter.shared.show("已切换至 \(profile.displayName)")
                            } label: {
                                Label(
                                    profile.displayName,
                                    systemImage: (service.backendPreference == .customBYOK && service.activeProfile?.id == profile.id) ? "checkmark" : "server.rack"
                                )
                            }
                        }
                    }
                }
                Section("快捷提问") {
                    ForEach(CodaAIAssistantService.hotQuestions, id: \.self) { q in
                        Button(q) {
                            askQuestion(q)
                        }
                    }
                }
                Section {
                    Button {
                        openSettingsSheet()
                    } label: {
                        Label("AI 设置与端侧检测", systemImage: "gearshape")
                    }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isDark ? Color.white.opacity(0.92) : Color.black.opacity(0.82))
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("快捷提问与切换后端")
            .accessibilityIdentifier("aiComposerPlusButton")

            ZStack(alignment: .leading) {
                if inputText.isEmpty {
                    Text("问功能怎么开 / 设置在哪里找…")
                        .font(.body)
                        .foregroundStyle(placeholderColor)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                }
                TextField("", text: $inputText, axis: .vertical)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .tint(userBubbleColor)
                    .lineLimit(1...4)
                    .focused($isInputFocused)
                    .submitLabel(.send)
                    .onSubmit { sendCurrent() }
                    .accessibilityLabel("提问输入框")
                    .accessibilityIdentifier("aiComposerTextField")
            }
            .padding(.vertical, 6)

            Button {
                sendCurrent()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(
                        canSend
                            ? .white
                            : (isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.42))
                    )
                    .frame(width: 32, height: 32)
                    .background(
                        canSend
                            ? userBubbleColor
                            : (isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)),
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("发送提问")
            .accessibilityIdentifier("aiComposerSendButton")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .modifier(
            GlassChromeModifier(
                shape: RoundedRectangle(cornerRadius: 24, style: .continuous),
                tint: isDark ? Color.white.opacity(0.12) : Color.white.opacity(0.86),
                strokeColors: glassStrokeColors,
                isDark: isDark
            )
        )
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                stops: [
                    .init(color: canvasBackground.opacity(0.0), location: 0.0),
                    .init(color: canvasBackground.opacity(0.76), location: 0.42),
                    .init(color: canvasBackground.opacity(0.95), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
    }

    // MARK: - Helpers

    private func openSettingsSheet() {
        service.refreshAppleIntelligenceAvailability()
        showSettingsSheet = true
    }

    private func askQuestion(_ question: String) {
        isInputFocused = false
        Task { await service.ask(question) }
    }

    private func sendCurrent() {
        let q = inputText
        guard !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        inputText = ""
        isInputFocused = false
        Task { await service.ask(q) }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.22)) {
            if service.isAsking {
                proxy.scrollTo("thinking-indicator", anchor: .bottom)
            } else if let last = service.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func copyToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        ToastCenter.shared.show("已复制回复内容")
    }

    private func perform(_ action: CodaAIActionID) {
        switch action {
        case .openGitHubIssue:
            CodaAIAssistantService.openGitHubIssuePage()
        case .openRepository:
            CodaAIAssistantService.openRepositoryPage()
        case .openListenTogether:
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                ListenTogetherService.shared.isSheetPresented = true
            }
        case .openSongRecognition:
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                SongRecognitionController.shared.open()
            }
        case .openHomeAndLibraryDisplay:
            openAfterDismiss(.settings(.subpage(.homeAndLibraryDisplay)))
        case .openBottomBarNavigation:
            openAfterDismiss(.settings(.subpage(.bottomBarAndNavigation)))
        case .openLockScreenAndIsland:
            #if os(iOS)
            openAfterDismiss(.settings(.subpage(.lockScreenAndIsland)))
            #else
            dismiss()
            #endif
        case .openAboutUpdates:
            openAfterDismiss(.settings(.about))
        case .openCustomBackground:
            openAfterDismiss(.settings(.customBackground))
        case .openLocalSync:
            openAfterDismiss(.settings(.sync))
        case .openAudioStudio:
            openAfterDismiss(.settings(.audioStudio))
        case .openLyricsStage:
            openAfterDismiss(.settings(.lyricsAndStage))
        case .openWidget:
            #if os(iOS)
            openAfterDismiss(.settings(.widget))
            #else
            dismiss()
            #endif
        case .openRuntimeMode:
            openAfterDismiss(.settings(.subpage(.runtimeModeAndExtensions)))
        case .openPlugins:
            openAfterDismiss(.settings(.plugins))
        case .openCustomSources:
            openAfterDismiss(.settings(.customSources))
        case .openStorage:
            openAfterDismiss(.settings(.storage))
        case .openListeningReport:
            openAfterDismiss(.listeningReport)
        }
    }

    private func openAfterDismiss(_ destination: Destination) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            openDestination(destination)
        }
    }
}

// MARK: - Subtle Liquid Glass Material Wrapper (iOS 16+ / macOS Compatible)

private struct GlassChromeModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color
    let strokeColors: [Color]
    let isDark: Bool

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(tint)
                }
            }
            .overlay {
                shape.stroke(
                    LinearGradient(
                        colors: strokeColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            }
            .shadow(color: Color.black.opacity(isDark ? 0.38 : 0.10), radius: 10, y: 4)
    }
}

// MARK: - Apple Intelligence Live Availability Card

private struct CodaAIAppleAvailabilityCard: View {
    @ObservedObject var service: CodaAIAssistantService
    let isDark: Bool

    var body: some View {
        let status = service.appleAvailability
        let tint: Color = status.isAvailable ? .green : (status == .modelNotReady ? .orange : .secondary)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: status.systemImage)
                    .foregroundStyle(tint)
                Text("Apple Intelligence 端侧：\(status.badgeText)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer()
                Button("重新检测") {
                    let refreshed = service.refreshAppleIntelligenceAvailability()
                    ToastCenter.shared.show("端侧状态：\(refreshed.badgeText)")
                }
                .font(.caption2)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            Text(status.statusMessage)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("仅检测与调用 SystemLanguageModel.default 端侧模型，不含系统内置 ChatGPT 扩展。")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(
            tint.opacity(isDark ? 0.14 : 0.08),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(tint.opacity(isDark ? 0.25 : 0.16), lineWidth: 0.75)
        )
        .accessibilityIdentifier("aiAppleAvailabilityCard")
    }
}

// MARK: - Dedicated AI Settings Sheet (Keeps Main Chat Clean)

private struct CodaAIAssistantSettingsSheet: View {
    @ObservedObject var service: CodaAIAssistantService
    @ObservedObject var settings: SettingsManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var showProviderPicker = false
    @State private var editingProfile: CodaCustomAPIProfile?

    var body: some View {
        NavigationStack {
            Form {
                Section("问答后端") {
                    Picker("问答后端", selection: $service.backendPreference) {
                        ForEach(CodaAIBackendPreference.allCases) { backend in
                            Text(backend.shortTitle).tag(backend)
                        }
                    }
                    .pickerStyle(.segmented)

                    CodaAIAppleAvailabilityCard(service: service, isDark: colorScheme == .dark)
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }

                Section {
                    Toggle(isOn: $settings.showHomeAIEntry) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("在推荐页显示 AI 入口")
                            Text("开启后显示在精选推荐下方、跨平台聚合漫游上方")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("推荐页入口")
                }

                Section {
                    if service.customProfiles.isEmpty {
                        Text("尚未添加 API 提供商。点击下方「添加提供商」，可从默认预设快速填入官方地址，或添加任意自定义地址。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(service.customProfiles) { profile in
                            let isSelected = service.activeProfile?.id == profile.id
                            let keySaved = service.apiKeyExists(for: profile.id)
                            let headerCount = service.customHeaderCount(for: profile.id)
                            let matchedPreset = CodaAIProviderPreset.preset(for: profile.presetID)
                            HStack(spacing: 10) {
                                Button {
                                    service.selectProfile(profile.id)
                                    ToastCenter.shared.show("已选用 \(profile.displayName)")
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? Theme.accent : .secondary)
                                        if let matchedPreset {
                                            CodaProviderBadgeIcon(preset: matchedPreset, size: 28)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(profile.displayName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text("\(profile.hostSummary) · \(profile.apiProtocol.title)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                            Text(profileMetaText(model: profile.model, hasKey: keySaved, headerCount: headerCount))
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 4)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingProfile = profile
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 30, height: 30)
                                        .background(Color.primary.opacity(0.06), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("编辑 \(profile.displayName)")
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button("删除", role: .destructive) {
                                    service.deleteProfile(profile.id)
                                }
                            }
                        }

                        if let active = service.activeProfile, active.effectiveModels.count > 1 {
                            Picker("当前模型", selection: Binding(
                                get: { active.model },
                                set: { service.updateActiveProfileModel($0) }
                            )) {
                                ForEach(active.effectiveModels, id: \.self) { modelID in
                                    Text(modelID).tag(modelID)
                                }
                            }
                        }
                    }

                    Button {
                        showProviderPicker = true
                    } label: {
                        Label("添加提供商", systemImage: "plus.circle.fill")
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityIdentifier("aiAddCustomAPIButton")

                    if !service.customProfiles.isEmpty {
                        Button("清除全部自定义配置", role: .destructive) {
                            service.clearAllCustomProfiles()
                            ToastCenter.shared.show("已清除全部自定义 API 配置与钥匙串凭据")
                        }
                    }
                } header: {
                    Text("API 提供商")
                } footer: {
                    Text("纯测试 / BYOK 配置：默认预设仅填入官方地址与协议、不含任何密钥；所有密钥与自定义请求头仅保存在本机系统钥匙串，绝不随备份导出，也不会附加任何预设来源或会话标头。")
                }

                Section("关于与反馈") {
                    Button {
                        CodaAIAssistantService.openRepositoryPage()
                    } label: {
                        HStack {
                            Text("更新与反馈仓库")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(CodaAIConfig.issueRepository)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("AI 助手设置")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                service.refreshAppleIntelligenceAvailability()
            }
            .sheet(isPresented: $showProviderPicker) {
                CodaProviderPickerSheet(service: service)
            }
            .sheet(item: $editingProfile) { profile in
                NavigationStack {
                    CodaCustomAPIEditorSheet(
                        service: service,
                        existingProfile: profile,
                        preset: CodaAIProviderPreset.preset(for: profile.presetID),
                        showsCancelButton: true,
                        onCompleted: { editingProfile = nil }
                    )
                }
                #if os(macOS)
                .frame(minWidth: 440, idealWidth: 480, minHeight: 560, idealHeight: 660)
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 520, idealHeight: 600)
        #endif
    }

    private func profileMetaText(model: String, hasKey: Bool, headerCount: Int) -> String {
        var parts: [String] = []
        parts.append(model.isEmpty ? "未填模型" : model)
        parts.append(hasKey ? "已存密钥" : "无密钥")
        if headerCount > 0 {
            parts.append("\(headerCount) 条请求头")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Provider Badge Icon

private struct CodaProviderBadgeIcon: View {
    let preset: CodaAIProviderPreset
    var size: CGFloat = 34
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Circle()
                .fill(preset.badgeColor)
                .frame(width: size, height: size)
            if preset.id == "openai" && colorScheme == .dark {
                Circle()
                    .stroke(Color.white.opacity(0.28), lineWidth: 0.75)
                    .frame(width: size, height: size)
            }
            if let text = preset.iconText {
                Text(text)
                    .font(.system(size: size * 0.40, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            } else {
                Image(systemName: preset.iconSymbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Provider Preset Picker Sheet (Native Coda Grouped Form)

private struct CodaProviderPickerSheet: View {
    @ObservedObject var service: CodaAIAssistantService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(CodaAIProviderPreset.allPresets) { preset in
                        NavigationLink {
                            CodaCustomAPIEditorSheet(
                                service: service,
                                existingProfile: nil,
                                preset: preset,
                                showsCancelButton: false,
                                onCompleted: { dismiss() }
                            )
                        } label: {
                            HStack(spacing: 14) {
                                CodaProviderBadgeIcon(preset: preset, size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(preset.subtitle)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 6)
                            }
                            .padding(.vertical, 3)
                        }
                        .accessibilityIdentifier("aiProviderPreset.\(preset.id)")
                    }
                } footer: {
                    Text("预设仅自动填入官方服务地址与推荐协议，需自填 API 密钥后使用。自定义地址可添加任意多个，所有密钥与请求头仅保存在本机系统钥匙串，离线秒答与端侧模型始终可用。")
                        .padding(.top, 4)
                }
            }
            .navigationTitle("添加提供商")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("aiProviderPickerCancelButton")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 540, idealHeight: 620)
        #endif
    }
}

// MARK: - Custom API Editor Sheet (Poki + DSH Go Capabilities, Native Coda Form Styling)

private struct CodaCustomAPIEditorSheet: View {
    @ObservedObject var service: CodaAIAssistantService
    let existingProfile: CodaCustomAPIProfile?
    let preset: CodaAIProviderPreset?
    let showsCancelButton: Bool
    let onCompleted: () -> Void

    private struct FallbackEntry: Identifiable, Equatable {
        let id = UUID()
        var url: String
    }

    @State private var name = ""
    @State private var baseURL = ""
    @State private var apiProtocol: CodaAIAPIProtocol = .auto
    @State private var fallbacks: [FallbackEntry] = []
    @State private var model = ""
    @State private var savedModels: [String] = []
    @State private var apiKey = ""
    @State private var isAPIKeyVisible = false
    @State private var hasStoredAPIKey = false
    @State private var clearStoredAPIKey = false
    @State private var customHeaders: [CodaAICustomHeader] = [CodaAICustomHeader()]
    @State private var visibleHeaderIDs: Set<UUID> = []
    @State private var isFetchingModels = false
    @State private var modelsError: String?
    @State private var discoveredModels: [String] = []
    @State private var showModelPicker = false
    @State private var loadedInitialValues = false

    private var isEditing: Bool { existingProfile != nil }

    private var editorTitle: String {
        if isEditing {
            return existingProfile?.displayName ?? "编辑配置"
        }
        if let preset, !preset.isCustom {
            return preset.name
        }
        return "自定义地址"
    }

    private var protocolFooterText: String {
        if apiProtocol == .anthropicMessages {
            return "原生 Anthropic Messages API（POST /messages）。仅发送官方必需的 x-api-key（若已填密钥）与 anthropic-version: \(CodaAIAPIProtocol.anthropicVersion)，不附带任何预设来源或会话标头。"
        }
        return "「自动」会先尝试 Responses API，地址不支持时自动改用 Chat Completions。仅支持 HTTPS 或本机回环地址（localhost / 127.0.0.1）。"
    }

    private var modelPlaceholder: String {
        preset?.suggestedModelPlaceholder ?? "模型 ID（必填，可手动输入）"
    }

    private var apiKeyFooterText: String {
        if apiProtocol == .anthropicMessages {
            return "可选。若填写，仅安全存入本机系统钥匙串，并以 x-api-key 仅发往此配置的服务地址。"
        }
        return "可选。若填写，仅安全存入本机系统钥匙串，且仅发往此配置的服务地址；留空则不发送 Authorization 头。"
    }

    private var canSave: Bool {
        CodaAIConfig.isValidRemoteEndpoint(baseURL)
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canFetchModels: Bool {
        CodaAIConfig.isValidRemoteEndpoint(baseURL) && !isFetchingModels
    }

    private var draftHeaderCount: Int {
        CodaAIConfig.sanitizedCustomHeaders(customHeaders).count
    }

    var body: some View {
        Form {
            if !isEditing, let preset, !preset.isCustom {
                Section {
                    HStack(spacing: 12) {
                        CodaProviderBadgeIcon(preset: preset, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("已按 \(preset.name) 预设填入")
                                .font(.subheadline.weight(.semibold))
                            Text("仅填入官方地址与协议，不包含任何 API 密钥或预设标头")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("名称") {
                    TextField("名称，例如测试网关（可选）", text: $name)
                        #if os(iOS)
                        .autocorrectionDisabled()
                        #endif
                        .accessibilityIdentifier("customAPINameField")
                }

                Section {
                    TextField("https://.../v1", text: $baseURL)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                        .accessibilityIdentifier("customAPIBaseURLField")

                    Picker("API 协议", selection: $apiProtocol) {
                        ForEach(CodaAIAPIProtocol.allCases) { proto in
                            Text(proto.title).tag(proto)
                        }
                    }
                    .accessibilityIdentifier("customAPIProtocolPicker")
                } header: {
                    Text("服务地址")
                } footer: {
                    Text(protocolFooterText)
                }

                Section {
                    ForEach($fallbacks) { $entry in
                        HStack(spacing: 8) {
                            TextField("备用地址 https://.../v1", text: $entry.url)
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                #endif
                            Button {
                                fallbacks.removeAll { $0.id == entry.id }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("移除备用地址")
                        }
                    }

                    Button {
                        fallbacks.append(FallbackEntry(url: ""))
                    } label: {
                        Label("添加备用地址", systemImage: "plus")
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityIdentifier("customAPIAddFallbackButton")
                } header: {
                    Text("备用地址")
                } footer: {
                    Text("主地址无法连接时，将按顺序尝试这些备用地址。")
                }

                Section {
                    TextField(modelPlaceholder, text: $model)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                        .accessibilityIdentifier("customAPIModelField")

                    Button {
                        fetchModelsList()
                    } label: {
                        HStack(spacing: 8) {
                            if isFetchingModels {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text(isFetchingModels ? "正在拉取模型列表…" : "从接口拉取模型列表")
                            Spacer()
                            if !savedModels.isEmpty {
                                Text("已选 \(savedModels.count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(canFetchModels ? Theme.accent : .secondary)
                    }
                    .disabled(!canFetchModels)
                    .accessibilityIdentifier("customAPIFetchModelsButton")

                    if let modelsError, !modelsError.isEmpty {
                        Text(modelsError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if !savedModels.isEmpty {
                        ForEach(savedModels, id: \.self) { item in
                            HStack {
                                Button {
                                    model = item
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: model == item ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(model == item ? Theme.accent : .secondary)
                                        Text(item)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                Button {
                                    savedModels.removeAll { $0 == item }
                                    if model == item {
                                        model = savedModels.first ?? ""
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("移除模型 \(item)")
                            }
                        }
                    }
                } header: {
                    Text("模型")
                } footer: {
                    Text("点击拉取会向当前服务地址发送标准 GET /models 请求并弹出搜索勾选列表，也可直接手动填写模型 ID。")
                }

                Section {
                    HStack(spacing: 8) {
                        Group {
                            if isAPIKeyVisible {
                                TextField(
                                    hasStoredAPIKey && !clearStoredAPIKey ? "已保存密钥（留空保持不变）" : "API 密钥（可选）",
                                    text: $apiKey
                                )
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                            } else {
                                SecureField(
                                    hasStoredAPIKey && !clearStoredAPIKey ? "已保存密钥（留空保持不变）" : "API 密钥（可选）",
                                    text: $apiKey
                                )
                            }
                        }
                        .accessibilityIdentifier("customAPIKeyField")

                        Button {
                            isAPIKeyVisible.toggle()
                        } label: {
                            Image(systemName: isAPIKeyVisible ? "eye.slash" : "eye")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isAPIKeyVisible ? "隐藏 API 密钥" : "显示 API 密钥")
                        .accessibilityIdentifier("customAPIKeyToggleVisibility")
                    }

                    if hasStoredAPIKey && !clearStoredAPIKey {
                        Button("清除已保存密钥", role: .destructive) {
                            clearStoredAPIKey = true
                            apiKey = ""
                        }
                        .font(.subheadline)
                    }
                } header: {
                    Text("API 密钥")
                } footer: {
                    Text(apiKeyFooterText)
                }

                Section {
                    ForEach($customHeaders) { $header in
                        let isVisible = visibleHeaderIDs.contains(header.id)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TextField("标头名称", text: $header.name)
                                    #if os(iOS)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    #endif
                                    .font(.subheadline)
                                    .accessibilityIdentifier("customAPIHeaderNameField")

                                if customHeaders.count > 1 || !header.isBlank {
                                    Button {
                                        customHeaders.removeAll { $0.id == header.id }
                                        if customHeaders.isEmpty {
                                            customHeaders.append(CodaAICustomHeader())
                                        }
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("删除请求头")
                                }
                            }

                            Divider()

                            HStack(spacing: 8) {
                                Group {
                                    if isVisible {
                                        TextField("标头值", text: $header.value)
                                            #if os(iOS)
                                            .textInputAutocapitalization(.never)
                                            .autocorrectionDisabled()
                                            #endif
                                    } else {
                                        SecureField("标头值", text: $header.value)
                                    }
                                }
                                .font(.subheadline)
                                .accessibilityIdentifier("customAPIHeaderValueField")

                                Button {
                                    if isVisible {
                                        visibleHeaderIDs.remove(header.id)
                                    } else {
                                        visibleHeaderIDs.insert(header.id)
                                    }
                                } label: {
                                    Image(systemName: isVisible ? "eye.slash" : "eye")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 26, height: 26)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(isVisible ? "隐藏标头值" : "显示标头值")
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Button {
                        customHeaders.append(CodaAICustomHeader())
                    } label: {
                        Label("添加请求头", systemImage: "plus")
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityIdentifier("customAPIAddHeaderButton")
                } header: {
                    HStack {
                        Text("自定义请求头")
                        if draftHeaderCount > 0 {
                            Text("（有效 \(draftHeaderCount) 条）")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("可选，默认完全空白且不附带任何预设来源、会话标头或自定义 User-Agent。仅当名称和值均非空时，才会随此配置的服务地址发送，值将安全存入本机钥匙串。")
                }

                if let existingProfile {
                    Section {
                        Button("删除此配置", role: .destructive) {
                            service.deleteProfile(existingProfile.id)
                            ToastCenter.shared.show("已删除配置")
                            onCompleted()
                        }
                    }
                }
            }
            .navigationTitle(editorTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if showsCancelButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { onCompleted() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveAndClose() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("customAPISaveButton")
                }
            }
            .onAppear(perform: loadInitialValuesIfNeeded)
            .sheet(isPresented: $showModelPicker) {
                CodaModelPickerSheet(
                    candidates: discoveredModels,
                    alreadyAdded: Set(savedModels + (model.isEmpty ? [] : [model]))
                ) { picked in
                    var merged = savedModels
                    for item in picked where !merged.contains(item) {
                        merged.append(item)
                    }
                    savedModels = merged
                    if model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first = picked.first {
                        model = first
                    }
                }
            }
    }

    private func loadInitialValuesIfNeeded() {
        guard !loadedInitialValues else { return }
        loadedInitialValues = true
        if let existing = existingProfile {
            name = existing.name
            baseURL = existing.baseURL
            apiProtocol = existing.apiProtocol
            fallbacks = existing.fallbackBaseURLs.map { FallbackEntry(url: $0) }
            model = existing.model
            savedModels = existing.effectiveModels
            hasStoredAPIKey = service.apiKeyExists(for: existing.id)
            let storedHeaders = service.loadHeaders(for: existing.id)
            customHeaders = storedHeaders.isEmpty ? [CodaAICustomHeader()] : storedHeaders
        } else if let preset {
            let draft = preset.makeDraftProfile()
            name = draft.name
            baseURL = draft.baseURL
            apiProtocol = draft.apiProtocol
        }
    }

    private func effectiveAPIKeyForFetch() -> String? {
        let typed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        if let existing = existingProfile, !clearStoredAPIKey {
            return service.loadAPIKey(for: existing.id)
        }
        return nil
    }

    private func fetchModelsList() {
        modelsError = nil
        isFetchingModels = true
        let primary = baseURL
        let backupList = fallbacks.map(\.url)
        let key = effectiveAPIKeyForFetch()
        let headers = customHeaders

        Task {
            defer { isFetchingModels = false }
            do {
                let list = try await CodaAIAssistantService.fetchModels(
                    baseURL: primary,
                    fallbackBaseURLs: backupList,
                    apiProtocol: apiProtocol,
                    apiKey: key,
                    customHeaders: headers
                )
                discoveredModels = list
                showModelPicker = true
            } catch {
                modelsError = error.localizedDescription
            }
        }
    }

    private func saveAndClose() {
        let profile = CodaCustomAPIProfile(
            id: existingProfile?.id ?? UUID(),
            name: name,
            baseURL: baseURL,
            fallbackBaseURLs: fallbacks.map(\.url),
            apiProtocol: apiProtocol,
            model: model,
            savedModels: savedModels,
            presetID: existingProfile?.presetID ?? (preset?.isCustom == false ? preset?.id : nil)
        )
        service.upsertProfile(
            profile,
            apiKeyDraft: apiKey,
            clearExistingAPIKey: clearStoredAPIKey,
            customHeaders: customHeaders,
            makeActive: true
        )
        ToastCenter.shared.show("已保存 \(profile.displayName)")
        onCompleted()
    }
}

// MARK: - Model Picker Sheet (Search & Multi-Select, DSH Go Style inside Native Coda Sheet)

private struct CodaModelPickerSheet: View {
    let candidates: [String]
    let alreadyAdded: Set<String>
    let onConfirm: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var picked: Set<String> = []

    private var visibleCandidates: [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return candidates }
        return candidates.filter { $0.lowercased().contains(q) }
    }

    private var selectableVisible: [String] {
        visibleCandidates.filter { !alreadyAdded.contains($0) }
    }

    private var allVisiblePicked: Bool {
        !selectableVisible.isEmpty && selectableVisible.allSatisfy { picked.contains($0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(visibleCandidates, id: \.self) { id in
                        let isAdded = alreadyAdded.contains(id)
                        let isPicked = picked.contains(id)
                        Button {
                            guard !isAdded else { return }
                            if isPicked {
                                picked.remove(id)
                            } else {
                                picked.insert(id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isAdded ? "checkmark.circle" : (isPicked ? "checkmark.circle.fill" : "circle"))
                                    .foregroundStyle(isAdded ? Color.secondary : (isPicked ? Theme.accent : Color.secondary))
                                Text(id)
                                    .font(.subheadline)
                                    .foregroundStyle(isAdded ? .secondary : .primary)
                                    .lineLimit(1)
                                Spacer()
                                if isAdded {
                                    Text("已添加")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isAdded)
                    }
                } header: {
                    HStack {
                        Text("共 \(candidates.count) 个候选模型")
                        Spacer()
                        if !selectableVisible.isEmpty {
                            Button(allVisiblePicked ? "取消全选" : "全选") {
                                if allVisiblePicked {
                                    picked.subtract(selectableVisible)
                                } else {
                                    picked.formUnion(selectableVisible)
                                }
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜索模型 ID")
            .navigationTitle("选择模型")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? "添加" : "添加 (\(picked.count))") {
                        let ordered = candidates.filter { picked.contains($0) }
                        onConfirm(ordered)
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
            .onAppear {
                if candidates.count <= 8 {
                    picked = Set(candidates.filter { !alreadyAdded.contains($0) })
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, idealWidth: 440, minHeight: 480, idealHeight: 540)
        #endif
    }
}

// MARK: - Home Entry Card (Aligned with AggregateRoamingBannerCard)

struct CodaAIHomeEntryCard: View {
    @ObservedObject private var service = CodaAIAssistantService.shared
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Theme.accent, Color.indigo.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Coda AI 助手")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(service.settingsTrailingBadge)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent.opacity(0.16), in: Capsule())
                            .foregroundStyle(Theme.accent)
                    }
                    Text("离线秒答 / Apple 端侧 / 自填 API Key")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .background(Color.primary.opacity(0.07), in: Circle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeAIEntryCard")
        .accessibilityLabel("打开 Coda AI 助手")
    }
}
