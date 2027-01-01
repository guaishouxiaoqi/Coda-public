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
    @State private var draftBaseURL = ""
    @State private var draftAPIKey = ""
    @State private var draftModel = ""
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
                settings: settings,
                draftBaseURL: $draftBaseURL,
                draftAPIKey: $draftAPIKey,
                draftModel: $draftModel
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

                VStack(spacing: 2) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [userBubbleColor, Color.indigo.opacity(0.92)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 30, height: 30)
                            .shadow(color: userBubbleColor.opacity(0.32), radius: 6, y: 2)
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.bottom, -7)
                    .zIndex(1)

                    Text("Coda AI 助手")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .modifier(GlassChromeModifier(shape: Capsule(), tint: glassTintFill, strokeColors: glassStrokeColors, isDark: isDark))
                        .accessibilityIdentifier("aiAssistantTitle")
                }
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
        draftBaseURL = service.customBaseURL
        draftModel = service.customModel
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
    @Binding var draftBaseURL: String
    @Binding var draftAPIKey: String
    @Binding var draftModel: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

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
                    TextField("Base URL（如 https://your-host/v1）", text: $draftBaseURL)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif

                    SecureField(service.hasCustomAPIKey ? "已保存 API Key（留空保持不变）" : "填入你自己的 API Key", text: $draftAPIKey)

                    TextField("模型名（必填，填入服务商支持的模型 ID）", text: $draftModel)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif

                    Button("保存配置") {
                        let state = service.saveCustomConfig(baseURL: draftBaseURL, apiKey: draftAPIKey, model: draftModel)
                        draftAPIKey = ""
                        switch state {
                        case .ready:
                            ToastCenter.shared.show("已保存自定义 API，在线问答已就绪")
                            dismiss()
                        case .offlineOnly:
                            ToastCenter.shared.show("当前为纯离线知识库秒答模式")
                            dismiss()
                        case .missingAPIKey:
                            ToastCenter.shared.show("已保存其他项，还需填写 API Key 才能启用在线问答")
                        case .missingBaseURL:
                            ToastCenter.shared.show("请填写有效的 HTTPS 接口地址（本机调试支持 localhost）")
                        case .missingModel:
                            ToastCenter.shared.show("已保存地址与 Key，还需填写模型名才能启用在线问答")
                        }
                    }

                    if service.hasCustomAPIKey || !service.customBaseURL.isEmpty || !service.customModel.isEmpty {
                        Button("清除配置（回到纯离线秒答）", role: .destructive) {
                            service.clearCustomConfig()
                            draftBaseURL = ""
                            draftAPIKey = ""
                            draftModel = ""
                            ToastCenter.shared.show("已清除自定义 API 配置，已回到纯离线秒答")
                        }
                    }
                } header: {
                    Text("自填 API Key（BYOK）")
                } footer: {
                    Text("纯 BYOK 配置：API Key 仅保存在本机系统钥匙串，绝不随备份导出，也不会使用任何内置个人 Key 或默认代理。")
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
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 500, idealHeight: 560)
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
