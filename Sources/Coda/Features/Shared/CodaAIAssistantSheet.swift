import SwiftUI

struct CodaAIAssistantSheet: View {
    @ObservedObject private var service = CodaAIAssistantService.shared
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openDestination) private var openDestination
    @State private var inputText = ""
    @State private var showKeyConfig = false
    @State private var draftBaseURL = ""
    @State private var draftAPIKey = ""
    @State private var draftModel = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(service.headerStatusText, systemImage: "sparkles")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button("清空") { service.clearHistory() }
                            .font(.caption)
                    }

                    Picker("问答后端", selection: $service.backendPreference) {
                        ForEach(CodaAIBackendPreference.allCases) { backend in
                            Text(backend.shortTitle).tag(backend)
                        }
                    }
                    .pickerStyle(.segmented)

                    if service.backendPreference == .appleIntelligence || showKeyConfig {
                        appleAvailabilityCard
                    }

                    if showKeyConfig {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(isOn: $settings.showHomeAIEntry) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("在推荐页显示 AI 入口")
                                        .font(.caption.weight(.semibold))
                                    Text("开启后显示在精选推荐下方、跨平台聚合漫游上方")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .controlSize(.small)
                            Divider()
                            Text("纯 BYOK 配置：填入你自己的 OpenAI 兼容接口地址、API Key 与模型名。API Key 仅保存在本机系统钥匙串，绝不随备份导出，也不会使用任何内置默认代理。")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            TextField("Base URL（如 https://your-host/v1）", text: $draftBaseURL)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                #endif
                            SecureField(service.hasCustomAPIKey ? "已保存 API Key（留空保持不变）" : "填入你自己的 API Key", text: $draftAPIKey)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                            TextField("模型名（必填，填入服务商支持的模型 ID）", text: $draftModel)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                            HStack(spacing: 8) {
                                Button("保存配置") {
                                    let state = service.saveCustomConfig(baseURL: draftBaseURL, apiKey: draftAPIKey, model: draftModel)
                                    draftAPIKey = ""
                                    switch state {
                                    case .ready:
                                        showKeyConfig = false
                                        ToastCenter.shared.show("已保存自定义 API，在线问答已就绪")
                                    case .offlineOnly:
                                        showKeyConfig = false
                                        ToastCenter.shared.show("当前为纯离线知识库秒答模式")
                                    case .missingAPIKey:
                                        ToastCenter.shared.show("已保存其他项，还需填写 API Key 才能启用在线问答")
                                    case .missingBaseURL:
                                        ToastCenter.shared.show("请填写有效的 HTTPS 接口地址（本机调试支持 localhost）")
                                    case .missingModel:
                                        ToastCenter.shared.show("已保存地址与 Key，还需填写模型名才能启用在线问答")
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)

                                if service.hasCustomAPIKey || !service.customBaseURL.isEmpty || !service.customModel.isEmpty {
                                    Button("清除配置（回到纯离线秒答）", role: .destructive) {
                                        service.clearCustomConfig()
                                        draftBaseURL = ""
                                        draftAPIKey = ""
                                        draftModel = ""
                                        showKeyConfig = false
                                        ToastCenter.shared.show("已清除自定义 API 配置，已回到纯离线秒答")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                        .padding(10)
                        .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CodaAIAssistantService.hotQuestions, id: \.self) { q in
                                Button {
                                    Task { await service.ask(q) }
                                } label: {
                                    Text(q)
                                        .font(.caption)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.secondary.opacity(0.14), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)

                Divider()

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(service.messages) { msg in
                                messageBubble(msg)
                                    .id(msg.id)
                            }
                            if service.isAsking {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text(service.activeStatusText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: service.messages.count) { _ in
                        if let last = service.messages.last {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                Divider()

                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        TextField("问功能怎么开 / 设置在哪里找…", text: $inputText)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { sendCurrent() }

                        Button {
                            sendCurrent()
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                        }
                        .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || service.isAsking)
                    }

                    Button {
                        CodaAIAssistantService.openRepositoryPage()
                    } label: {
                        Text("更新与反馈仓库：\(CodaAIConfig.issueRepository)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .navigationTitle("Coda AI 助手")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        service.refreshAppleIntelligenceAvailability()
                        draftBaseURL = service.customBaseURL
                        draftModel = service.customModel
                        showKeyConfig.toggle()
                    } label: {
                        Image(systemName: showKeyConfig ? "gearshape.fill" : "gearshape")
                    }
                    .accessibilityLabel("自定义 AI API 与端侧状态")
                }
            }
            .onAppear {
                service.refreshAppleIntelligenceAvailability()
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 540, minHeight: 560, idealHeight: 640)
        #endif
    }

    private var appleAvailabilityCard: some View {
        let status = service.appleAvailability
        let tint: Color = status.isAvailable ? .green : (status == .modelNotReady ? .orange : .secondary)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: status.systemImage)
                    .foregroundStyle(tint)
                Text("Apple Intelligence 端侧：\(status.badgeText)")
                    .font(.caption.weight(.semibold))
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
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func messageBubble(_ msg: CodaAIChatMessage) -> some View {
        VStack(alignment: msg.isUser ? .trailing : .leading, spacing: 6) {
            HStack {
                if msg.isUser { Spacer(minLength: 48) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(msg.text)
                        .font(.callout)
                        .textSelection(.enabled)
                        .foregroundStyle(msg.isUser ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            msg.isUser ? Theme.accent : Color.secondary.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
                if !msg.isUser { Spacer(minLength: 32) }
            }

            if !msg.isUser && !msg.actions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(msg.actions) { action in
                        Button {
                            perform(action)
                        } label: {
                            Label(action.label, systemImage: action.systemImage)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Theme.accent.opacity(0.14), in: Capsule())
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private func sendCurrent() {
        let q = inputText
        inputText = ""
        Task { await service.ask(q) }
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
