import Foundation
import Testing
@testable import CodaCore

@Suite("Coda AI Assistant (Offline KB + Apple Intelligence + Strict BYOK)")
struct CodaAIAssistantTests {
    @Test func knowledgeSearchMatchesCurrentV174And0135Entries() {
        #expect(CodaAIAssistantService.searchKnowledge(query: "自动隐藏 0 首空歌单").first?.id == "empty-playlists")
        #expect(CodaAIAssistantService.searchKnowledge(query: "空歌单").first?.actions.contains(.openHomeAndLibraryDisplay) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "底栏样式").first?.id == "bottom-bar")
        #expect(CodaAIAssistantService.searchKnowledge(query: "四格一体式底栏").first?.actions.contains(.openBottomBarNavigation) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "灵动岛进度圈").first?.id == "dynamic-island-ring")
        #expect(CodaAIAssistantService.searchKnowledge(query: "进度圈").first?.actions.contains(.openLockScreenAndIsland) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "检查更新").first?.id == "updates-repo")
        #expect(CodaAIAssistantService.searchKnowledge(query: "更新源").first?.answer.contains("guaishouxiaoqi/Coda-public") == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "Apple Intelligence 端侧").first?.id == "ai-byok")
        #expect(CodaAIAssistantService.searchKnowledge(query: "FoundationModels").first?.id == "ai-byok")
        #expect(CodaAIAssistantService.searchKnowledge(query: "推荐页 AI").first?.id == "ai-byok")
        #expect(CodaAIAssistantService.searchKnowledge(query: "AI 入口").first?.id == "ai-byok")
        #expect(CodaAIAssistantService.searchKnowledge(query: "添加提供商").first?.id == "ai-byok")
        #expect(CodaAIAssistantService.searchKnowledge(query: "Anthropic").first?.id == "ai-byok")

        #expect(CodaAIAssistantService.searchKnowledge(query: "高斯模糊").first?.id == "custom-bg")
        #expect(CodaAIAssistantService.searchKnowledge(query: "听歌识曲").first?.id == "song-recognition")
        #expect(CodaAIAssistantService.searchKnowledge(query: "免登录").first?.id == "local-sync")
        #expect(CodaAIAssistantService.searchKnowledge(query: "反馈bug").first?.actions.contains(.openGitHubIssue) == true)
    }

    @Test func knowledgeBaseContainsNoRemovedOrLegacyProxyReferences() {
        for item in CodaAIAssistantService.knowledgeBase {
            let combined = "\(item.title) \(item.answer)"
            #expect(!combined.contains("滚动收缩底栏"))
            #expect(!combined.contains("91vrvd/Coda"))
            #expect(!combined.contains("megaseek"))
            #expect(!combined.contains("workers.dev"))
            #expect(!combined.contains("免费 AI 剩余"))
        }
        #expect(!CodaAIAssistantService.systemPrompt.contains("megaseek"))
        #expect(!CodaAIAssistantService.systemPrompt.contains("91vrvd/Coda"))
    }

    @Test func actionTagParserExtractsAndCleansReply() {
        let raw = "你可以在设置开启自动隐藏空歌单或切换底栏。\n[ACTION:openHomeAndLibraryDisplay] [ACTION:openBottomBarNavigation] [ACTION:openHomeAndLibraryDisplay]"
        let parsed = CodaAIAssistantService.parseActions(from: raw)
        #expect(!parsed.cleanText.contains("[ACTION:"))
        #expect(parsed.actions == [.openHomeAndLibraryDisplay, .openBottomBarNavigation])
    }

    @Test func offlineFallbackReturnsNoticeAndActionableButtons() {
        let plain = CodaAIAssistantService.buildOfflineAnswer(for: "怎么把 LiveContainer 数据导出来")
        #expect(plain.isOfflineFallback)
        #expect(plain.actions.contains(.openLocalSync))

        let intercepted = CodaAIAssistantService.buildOfflineAnswer(
            for: "自动隐藏 0 首空歌单",
            noticePrefix: CodaAIConnectionState.missingAPIKey.offlineNoticePrefix
        )
        #expect(intercepted.isOfflineFallback)
        #expect(intercepted.text.contains("API Key"))
        #expect(intercepted.actions.contains(.openHomeAndLibraryDisplay))
    }

    @Test func endpointNormalizationAndStrictBYOKGuard() {
        #expect(CodaAIConfig.normalizeEndpointURL("") == "")
        #expect(CodaAIConfig.normalizeEndpointURL("https://example.com/v1") == "https://example.com/v1/chat/completions")
        #expect(CodaAIConfig.normalizeEndpointURL("https://example.com/v1/") == "https://example.com/v1/chat/completions")
        #expect(CodaAIConfig.normalizeEndpointURL("https://example.com/custom/chat/completions") == "https://example.com/custom/chat/completions")
        #expect(CodaAIConfig.normalizeEndpointURL("http://localhost:11434/v1") == "http://localhost:11434/v1/chat/completions")

        #expect(!CodaAIConfig.isValidRemoteEndpoint("http://insecure.example.com/v1"))
        #expect(CodaAIConfig.isValidRemoteEndpoint("http://localhost:11434/v1"))
        #expect(CodaAIConfig.isValidRemoteEndpoint("https://example.com/v1"))

        #expect(
            CodaAIAssistantService.resolveConnectionState(customBaseURL: "", customAPIKey: nil, customModel: "")
                == .offlineOnly
        )
        #expect(
            CodaAIAssistantService.resolveConnectionState(customBaseURL: "https://example.com/v1", customAPIKey: "", customModel: "my-model")
                == .missingAPIKey
        )
        #expect(
            CodaAIAssistantService.resolveConnectionState(customBaseURL: "", customAPIKey: "user-key-placeholder", customModel: "my-model")
                == .missingBaseURL
        )
        #expect(
            CodaAIAssistantService.resolveConnectionState(customBaseURL: "http://insecure.example.com/v1", customAPIKey: "user-key-placeholder", customModel: "my-model")
                == .missingBaseURL
        )
        #expect(
            CodaAIAssistantService.resolveConnectionState(customBaseURL: "https://example.com/v1", customAPIKey: "user-key-placeholder", customModel: "")
                == .missingModel
        )

        let ready = CodaAIAssistantService.resolveConnectionState(
            customBaseURL: "https://example.com/v1",
            customAPIKey: "user-key-placeholder",
            customModel: "my-model"
        )
        #expect(ready.canCallRemote)
        #expect(ready.readyConnection?.endpointURL == "https://example.com/v1/chat/completions")
        #expect(ready.readyConnection?.model == "my-model")
    }

    @Test func appleIntelligenceAvailabilityMappingIsObjectiveAndRegionAware() {
        #expect(AppleIntelligenceAvailability.available.isAvailable)
        #expect(AppleIntelligenceAvailability.available.badgeText == "端侧可用")

        let unavailableCases: [AppleIntelligenceAvailability] = [
            .deviceNotEligible,
            .appleIntelligenceNotEnabled,
            .modelNotReady,
            .osTooOld,
            .frameworkUnavailable,
            .unknown("futureReason"),
        ]
        for state in unavailableCases {
            #expect(!state.isAvailable)
            #expect(!state.badgeText.isEmpty)
            #expect(!state.statusMessage.contains("去设置打开"))
            #expect(state.statusMessage.contains("离线秒答"))
            #expect(state.statusMessage.contains("API Key"))
        }

        let regionAware = AppleIntelligenceAvailability.appleIntelligenceNotEnabled.statusMessage
        #expect(regionAware.contains("地区"))
        #expect(regionAware.contains("国行"))
        #expect(!regionAware.contains("ChatGPT"))
    }

    @Test func executionPlanDegradesGracefullyAcrossBackends() {
        let readyConn = ResolvedAIConnection(
            endpointURL: "https://example.com/v1/chat/completions",
            apiKey: "user-key-placeholder",
            model: "my-model"
        )

        #expect(
            CodaAIAssistantService.resolveExecutionPlan(
                preference: .offlineOnly,
                appleAvailability: .available,
                byokState: .ready(readyConn)
            ) == .offlineOnly(noticePrefix: nil)
        )

        #expect(
            CodaAIAssistantService.resolveExecutionPlan(
                preference: .appleIntelligence,
                appleAvailability: .available,
                byokState: .offlineOnly
            ) == .appleIntelligence
        )

        if case .offlineOnly(let notice) = CodaAIAssistantService.resolveExecutionPlan(
            preference: .appleIntelligence,
            appleAvailability: .appleIntelligenceNotEnabled,
            byokState: .offlineOnly
        ) {
            #expect(notice?.contains("appleIntelligenceNotEnabled") == true)
            #expect(notice?.contains("离线知识库") == true)
        } else {
            Issue.record("Expected offline fallback when Apple Intelligence is unavailable and BYOK is unconfigured")
        }

        if case .customBYOK(let conn, let fallbackNotice) = CodaAIAssistantService.resolveExecutionPlan(
            preference: .appleIntelligence,
            appleAvailability: .appleIntelligenceNotEnabled,
            byokState: .ready(readyConn)
        ) {
            #expect(conn == readyConn)
            #expect(fallbackNotice?.contains("自定义 API") == true)
        } else {
            Issue.record("Expected BYOK fallback when Apple Intelligence is unavailable and BYOK is configured")
        }

        if case .offlineOnly(let notice) = CodaAIAssistantService.resolveExecutionPlan(
            preference: .customBYOK,
            appleAvailability: .available,
            byokState: .missingAPIKey
        ) {
            #expect(notice?.contains("API Key") == true)
        } else {
            Issue.record("Expected strict BYOK guard to block incomplete API config")
        }

        #expect(
            CodaAIAssistantService.resolveExecutionPlan(
                preference: .customBYOK,
                appleAvailability: .appleIntelligenceNotEnabled,
                byokState: .ready(readyConn)
            ) == .customBYOK(readyConn, fallbackNotice: nil)
        )
    }

    @Test func releaseRepositoryPointsToCodaPublic() {
        #expect(CodaAIConfig.issueRepository == "guaishouxiaoqi/Coda-public")
        #expect(CodaAIConfig.repositoryURL == "https://github.com/guaishouxiaoqi/Coda-public")
    }

    @Test func baseURLNormalizationFallbacksAndProtocolSequence() {
        #expect(CodaAIConfig.normalizeBaseURL("https://gw.example.com/v1/") == "https://gw.example.com/v1")
        #expect(CodaAIConfig.normalizeBaseURL("https://gw.example.com/v1/responses") == "https://gw.example.com/v1")
        #expect(CodaAIConfig.normalizeBaseURL("https://gw.example.com/v1/chat/completions") == "https://gw.example.com/v1")
        #expect(CodaAIConfig.normalizeBaseURL("https://gw.example.com/v1/models") == "https://gw.example.com/v1")

        #expect(CodaAIConfig.endpointURL(for: "https://gw.example.com", path: "/responses") == "https://gw.example.com/v1/responses")
        #expect(CodaAIConfig.endpointURL(for: "https://gw.example.com/v1", path: "/models") == "https://gw.example.com/v1/models")
        #expect(CodaAIConfig.endpointURL(for: "https://gw.example.com/v2", path: "/chat/completions") == "https://gw.example.com/v2/chat/completions")

        let ordered = CodaAIConfig.orderedValidBaseURLs(
            primary: "https://primary.example.com/v1/",
            fallbacks: [
                "",
                "http://insecure.example.com/v1",
                "https://primary.example.com/v1",
                "https://backup1.example.com/v1",
                "http://127.0.0.1:8080/v1",
                "https://backup1.example.com/v1/",
            ]
        )
        #expect(ordered == [
            "https://primary.example.com/v1",
            "https://backup1.example.com/v1",
            "http://127.0.0.1:8080/v1",
        ])

        #expect(CodaAIAPIProtocol.auto.attemptSequence == [.responses, .chatCompletions])
        #expect(CodaAIAPIProtocol.responses.attemptSequence == [.responses])
        #expect(CodaAIAPIProtocol.chatCompletions.attemptSequence == [.chatCompletions])
        #expect(CodaAIAPIProtocol.anthropicMessages.attemptSequence == [.anthropicMessages])
        #expect(CodaAIAPIProtocol.anthropicMessages.endpointPath == "/messages")

        #expect(CodaAIAssistantService.shouldFallbackToChatCompletions(statusCode: 404))
        #expect(CodaAIAssistantService.shouldFallbackToChatCompletions(statusCode: 405))
        #expect(CodaAIAssistantService.shouldFallbackToChatCompletions(statusCode: 400))
        #expect(!CodaAIAssistantService.shouldFallbackToChatCompletions(statusCode: 401))
        #expect(!CodaAIAssistantService.shouldFallbackToChatCompletions(statusCode: 403))
        #expect(CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 502))
        #expect(!CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 401))
    }

    @Test func requestsCarryZeroPresetClientHeadersAndOnlyDualNonEmptyCustomHeaders() {
        let headers: [CodaAICustomHeader] = [
            CodaAICustomHeader(name: "", value: ""),
            CodaAICustomHeader(name: "X-Name-Only", value: "   "),
            CodaAICustomHeader(name: "   ", value: "value-only"),
            CodaAICustomHeader(name: "X-Bad\nName", value: "val"),
            CodaAICustomHeader(name: "X-Test-Header", value: "alpha"),
            CodaAICustomHeader(name: "x-test-header", value: "beta"),
        ]
        let sanitized = CodaAIConfig.sanitizedCustomHeaders(headers)
        #expect(sanitized.count == 1)
        #expect(sanitized.first?.value == "beta")

        let noKeyReq = CodaAIAssistantService.buildChatRequest(
            baseURL: "https://gw.example.com/v1",
            apiProtocol: .responses,
            apiKey: nil,
            customHeaders: [CodaAICustomHeader(name: "", value: "")],
            model: "test-model",
            question: "你好",
            context: "",
            platformName: "iOS/iPadOS"
        )
        #expect(noKeyReq?.url?.absoluteString == "https://gw.example.com/v1/responses")
        let noKeyHeaders = noKeyReq?.allHTTPHeaderFields ?? [:]
        #expect(noKeyHeaders["Authorization"] == nil)
        #expect(noKeyHeaders["User-Agent"] == nil)
        #expect(noKeyHeaders["x-opencode-session"] == nil)
        #expect(noKeyHeaders["X-Title"] == nil)
        #expect(noKeyHeaders["HTTP-Referer"] == nil)
        #expect(!noKeyHeaders.keys.contains(where: { $0.lowercased().contains("coda") || $0.lowercased().contains("user-agent") }))

        let modelsReq = CodaAIAssistantService.buildModelsRequest(
            baseURL: "https://gw.example.com/v1",
            apiKey: "test-token",
            customHeaders: headers
        )
        #expect(modelsReq?.url?.absoluteString == "https://gw.example.com/v1/models")
        #expect(modelsReq?.httpMethod == "GET")
        let modelHeaders = modelsReq?.allHTTPHeaderFields ?? [:]
        #expect(modelHeaders["Authorization"] == "Bearer test-token")
        #expect(modelHeaders["User-Agent"] == nil)
        #expect(modelHeaders["X-Name-Only"] == nil)
        #expect(modelHeaders["x-test-header"] == "beta")
    }

    @Test func responseAndModelsParsingSupportsResponsesAndChatCompletions() throws {
        let modelsJSON = #"{"data":[{"id":"model-b"},{"id":"model-a"},{"id":"model-b"}]}"#
        let parsedModels = CodaAIAssistantService.parseDiscoveredModels(from: Data(modelsJSON.utf8))
        #expect(parsedModels == ["model-a", "model-b"])

        let altModelsJSON = #"{"models":[{"name":"local-1"},{"id":"local-2"}]}"#
        #expect(CodaAIAssistantService.parseDiscoveredModels(from: Data(altModelsJSON.utf8)) == ["local-1", "local-2"])

        let responsesDirectJSON = #"{"output_text":"来自 Responses 的回复"}"#
        #expect(CodaAIAssistantService.parseResponseText(from: Data(responsesDirectJSON.utf8), apiProtocol: .responses) == "来自 Responses 的回复")

        let responsesArrayJSON = #"{"output":[{"content":[{"type":"output_text","text":"段落一"},{"type":"output_text","text":"段落二"}]}]}"#
        #expect(CodaAIAssistantService.parseResponseText(from: Data(responsesArrayJSON.utf8), apiProtocol: .responses) == "段落一\n段落二")

        let chatJSON = #"{"choices":[{"message":{"content":"来自 Chat Completions 的回复"}}]}"#
        #expect(CodaAIAssistantService.parseResponseText(from: Data(chatJSON.utf8), apiProtocol: .chatCompletions) == "来自 Chat Completions 的回复")
        #expect(CodaAIAssistantService.parseResponseText(from: Data(chatJSON.utf8), apiProtocol: .responses) == nil)
    }

    @Test func profileKeychainCredentialsAreIsolatedAndClearedOnDelete() {
        #if DEBUG
        CodaAIKeychainStore.resetTestMemoryStore()
        #endif
        let idA = UUID()
        let idB = UUID()
        CodaAIKeychainStore.saveAPIKey("key-a", for: idA)
        CodaAIKeychainStore.saveHeaders([CodaAICustomHeader(name: "X-A", value: "1"), CodaAICustomHeader(name: "", value: "ignored")], for: idA)
        CodaAIKeychainStore.saveAPIKey("key-b", for: idB)
        CodaAIKeychainStore.saveHeaders([CodaAICustomHeader(name: "X-B", value: "2")], for: idB)

        #expect(CodaAIKeychainStore.loadAPIKey(for: idA) == "key-a")
        #expect(CodaAIKeychainStore.loadHeaders(for: idA).count == 1)
        #expect(CodaAIKeychainStore.loadHeaders(for: idA).first?.name == "X-A")
        #expect(CodaAIKeychainStore.loadAPIKey(for: idB) == "key-b")
        #expect(CodaAIKeychainStore.loadHeaders(for: idB).first?.name == "X-B")

        CodaAIKeychainStore.clearAllCredentials(for: idA)
        #expect(CodaAIKeychainStore.loadAPIKey(for: idA) == nil)
        #expect(CodaAIKeychainStore.loadHeaders(for: idA).isEmpty)
        #expect(CodaAIKeychainStore.loadAPIKey(for: idB) == "key-b")
        #expect(CodaAIKeychainStore.loadHeaders(for: idB).count == 1)

        let profileWithoutKey = CodaCustomAPIProfile(
            id: idB,
            name: "本机测试网关",
            baseURL: "http://127.0.0.1:11434/v1",
            fallbackBaseURLs: ["https://backup.example.com/v1"],
            apiProtocol: .auto,
            model: "local-test"
        )
        let state = CodaAIAssistantService.resolveConnectionState(
            profile: profileWithoutKey,
            apiKey: nil,
            customHeaders: []
        )
        #expect(state.canCallRemote)
        #expect(state.readyConnection?.baseURLs.count == 2)
        #expect(state.readyConnection?.apiKey.isEmpty == true)
    }

    @Test func providerPresetsContainOfficialDefaultsAndZeroTrackingHeaders() {
        let all = CodaAIProviderPreset.allPresets
        #expect(all.count == 7)
        #expect(CodaAIProviderPreset.defaultPresets.count == 6)
        #expect(all.map(\.id) == ["openai", "anthropic", "deepseek", "gemini", "openrouter", "siliconflow", "custom"])

        for preset in CodaAIProviderPreset.defaultPresets {
            #expect(!preset.isCustom)
            #expect(preset.baseURL.hasPrefix("https://"))
            #expect(CodaAIConfig.isValidRemoteEndpoint(preset.baseURL))
            let draft = preset.makeDraftProfile()
            #expect(draft.name == preset.name)
            #expect(draft.baseURL == preset.baseURL)
            #expect(draft.apiProtocol == preset.apiProtocol)
            #expect(draft.model.isEmpty)
            #expect(draft.presetID == preset.id)
            #expect(draft.fallbackBaseURLs.isEmpty)
        }

        #expect(CodaAIProviderPreset.openai.baseURL == "https://api.openai.com/v1")
        #expect(CodaAIProviderPreset.openai.apiProtocol == .auto)
        #expect(CodaAIProviderPreset.anthropic.baseURL == "https://api.anthropic.com/v1")
        #expect(CodaAIProviderPreset.anthropic.apiProtocol == .anthropicMessages)
        #expect(CodaAIProviderPreset.deepseek.baseURL == "https://api.deepseek.com/v1")
        #expect(CodaAIProviderPreset.deepseek.apiProtocol == .chatCompletions)
        #expect(CodaAIProviderPreset.gemini.baseURL == "https://generativelanguage.googleapis.com/v1beta/openai")
        #expect(CodaAIProviderPreset.gemini.apiProtocol == .chatCompletions)
        #expect(CodaAIProviderPreset.openrouter.baseURL == "https://openrouter.ai/api/v1")
        #expect(CodaAIProviderPreset.openrouter.apiProtocol == .chatCompletions)
        #expect(CodaAIProviderPreset.siliconflow.baseURL == "https://api.siliconflow.cn/v1")
        #expect(CodaAIProviderPreset.siliconflow.apiProtocol == .chatCompletions)

        let customDraft = CodaAIProviderPreset.custom.makeDraftProfile()
        #expect(CodaAIProviderPreset.custom.isCustom)
        #expect(customDraft.name.isEmpty)
        #expect(customDraft.baseURL.isEmpty)
        #expect(customDraft.apiProtocol == .auto)
        #expect(customDraft.presetID == nil)

        // OpenRouter preset must never attach source/title tracking headers.
        let orReq = CodaAIAssistantService.buildChatRequest(
            baseURL: CodaAIProviderPreset.openrouter.baseURL,
            apiProtocol: CodaAIProviderPreset.openrouter.apiProtocol,
            apiKey: "user-token",
            customHeaders: [CodaAICustomHeader()],
            model: "openai/gpt-4o-mini",
            question: "测试",
            context: "",
            platformName: "iOS/iPadOS"
        )
        let orHeaders = orReq?.allHTTPHeaderFields ?? [:]
        #expect(orHeaders["Authorization"] == "Bearer user-token")
        #expect(orHeaders["X-Title"] == nil)
        #expect(orHeaders["HTTP-Referer"] == nil)
        #expect(orHeaders["x-opencode-session"] == nil)
        #expect(orHeaders["User-Agent"] == nil)
    }

    @Test func endpointNormalizationSupportsGeminiOpenAIAndAnthropicPaths() {
        let geminiBase = "https://generativelanguage.googleapis.com/v1beta/openai"
        #expect(CodaAIConfig.endpointURL(for: geminiBase, path: "/chat/completions") == "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")
        #expect(CodaAIConfig.endpointURL(for: geminiBase, path: "/models") == "https://generativelanguage.googleapis.com/v1beta/openai/models")
        #expect(CodaAIConfig.normalizeBaseURL("\(geminiBase)/chat/completions") == geminiBase)

        let anthropicBase = "https://api.anthropic.com/v1"
        #expect(CodaAIConfig.endpointURL(for: anthropicBase, path: "/messages") == "https://api.anthropic.com/v1/messages")
        #expect(CodaAIConfig.endpointURL(for: anthropicBase, path: "/models") == "https://api.anthropic.com/v1/models")
        #expect(CodaAIConfig.normalizeBaseURL("\(anthropicBase)/messages") == anthropicBase)
        #expect(CodaAIConfig.endpointURL(for: "https://api.anthropic.com", path: "/messages") == "https://api.anthropic.com/v1/messages")
    }

    @Test func anthropicMessagesRequestParsingAndErrorHandling() throws {
        let chatReq = CodaAIAssistantService.buildChatRequest(
            baseURL: "https://api.anthropic.com/v1",
            apiProtocol: .anthropicMessages,
            apiKey: "sk-ant-test-placeholder",
            customHeaders: [CodaAICustomHeader(name: "X-Custom-Test", value: "ok"), CodaAICustomHeader()],
            model: "claude-sonnet-4-20250514",
            question: "底栏怎么切换",
            context: "参考内容",
            platformName: "iOS/iPadOS"
        )
        #expect(chatReq?.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(chatReq?.httpMethod == "POST")
        let chatHeaders = chatReq?.allHTTPHeaderFields ?? [:]
        #expect(chatHeaders["x-api-key"] == "sk-ant-test-placeholder")
        #expect(chatHeaders["anthropic-version"] == "2023-06-01")
        #expect(chatHeaders["Authorization"] == nil)
        #expect(chatHeaders["X-Custom-Test"] == "ok")
        #expect(chatHeaders["User-Agent"] == nil)
        #expect(chatHeaders["X-Title"] == nil)
        #expect(chatHeaders["HTTP-Referer"] == nil)
        #expect(chatHeaders["x-opencode-session"] == nil)

        let bodyData = try #require(chatReq?.httpBody)
        let bodyJSON = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(bodyJSON["model"] as? String == "claude-sonnet-4-20250514")
        #expect((bodyJSON["system"] as? String)?.isEmpty == false)
        #expect((bodyJSON["max_tokens"] as? Int ?? 0) > 0)
        let messages = try #require(bodyJSON["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        #expect(messages.first?["role"] as? String == "user")

        let modelsReq = CodaAIAssistantService.buildModelsRequest(
            baseURL: "https://api.anthropic.com/v1",
            apiProtocol: .anthropicMessages,
            apiKey: "sk-ant-test-placeholder",
            customHeaders: []
        )
        #expect(modelsReq?.url?.absoluteString == "https://api.anthropic.com/v1/models")
        #expect(modelsReq?.allHTTPHeaderFields?["x-api-key"] == "sk-ant-test-placeholder")
        #expect(modelsReq?.allHTTPHeaderFields?["anthropic-version"] == "2023-06-01")
        #expect(modelsReq?.allHTTPHeaderFields?["Authorization"] == nil)

        let anthropicNoKeyReq = CodaAIAssistantService.buildModelsRequest(
            baseURL: "https://api.anthropic.com/v1",
            apiProtocol: .anthropicMessages,
            apiKey: nil,
            customHeaders: []
        )
        #expect(anthropicNoKeyReq?.allHTTPHeaderFields?["x-api-key"] == nil)
        #expect(anthropicNoKeyReq?.allHTTPHeaderFields?["anthropic-version"] == "2023-06-01")

        let replyJSON = #"{"id":"msg_1","type":"message","content":[{"type":"thinking","thinking":"..."},{"type":"text","text":"第一段"},{"type":"text","text":"第二段"}]}"#
        #expect(CodaAIAssistantService.parseResponseText(from: Data(replyJSON.utf8), apiProtocol: .anthropicMessages) == "第一段\n第二段")
        let openAIStyleJSON = #"{"choices":[{"message":{"content":"不该误解析"}}]}"#
        #expect(CodaAIAssistantService.parseResponseText(from: Data(openAIStyleJSON.utf8), apiProtocol: .anthropicMessages) == nil)

        // Auth failures must stop fallback URL hopping; transient errors may retry next base URL.
        #expect(!CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 401))
        #expect(!CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 403))
        #expect(CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 429))
        #expect(CodaAIAssistantService.shouldTryNextBaseURL(statusCode: 500))
    }

    @Test func versionMatches0136AndPackagedIPANameIncludesVersion() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CodaCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
        let xcconfig = try String(contentsOf: root.appendingPathComponent("Sources/iOS&iPadOS/Config/Shared.xcconfig"), encoding: .utf8)
        let projectYML = try String(contentsOf: root.appendingPathComponent("ios/project.yml"), encoding: .utf8)
        let pbxproj = try String(contentsOf: root.appendingPathComponent("ios/CodaIOS.xcodeproj/project.pbxproj"), encoding: .utf8)
        let workflow = try String(contentsOf: root.appendingPathComponent(".github/workflows/ios-validation.yml"), encoding: .utf8)
        let settingsManager = try String(contentsOf: root.appendingPathComponent("Sources/Coda/Core/Storage/SettingsManager.swift"), encoding: .utf8)
        #expect(xcconfig.contains("MARKETING_VERSION = 0.1.36"))
        #expect(projectYML.contains("MARKETING_VERSION: 0.1.36"))
        #expect(pbxproj.contains("MARKETING_VERSION = 0.1.36;"))
        #expect(!pbxproj.contains("MARKETING_VERSION = 0.1.35;"))
        #expect(workflow.contains("test \"$VERSION\" = \"0.1.36\""))
        #expect(workflow.contains("Coda-iOS-unsigned-${VERSION}.ipa"))
        #expect(workflow.contains("Coda-iOS-unsigned-0.1.36.ipa"))
        #expect(settingsManager.contains("static let showHomeAIEntry = \"settings.showHomeAIEntry\""))
        #expect(settingsManager.contains("showHomeAIEntry = defaults.bool(forKey: Keys.showHomeAIEntry)"))
    }
}
