import Foundation
import Testing
@testable import CodaCore

@Suite("Coda AI Assistant (Offline KB + Strict BYOK)")
struct CodaAIAssistantTests {
    @Test func knowledgeSearchMatchesCurrentV174And0133Entries() {
        #expect(CodaAIAssistantService.searchKnowledge(query: "自动隐藏 0 首空歌单").first?.id == "empty-playlists")
        #expect(CodaAIAssistantService.searchKnowledge(query: "空歌单").first?.actions.contains(.openHomeAndLibraryDisplay) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "底栏样式").first?.id == "bottom-bar")
        #expect(CodaAIAssistantService.searchKnowledge(query: "四格一体式底栏").first?.actions.contains(.openBottomBarNavigation) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "灵动岛进度圈").first?.id == "dynamic-island-ring")
        #expect(CodaAIAssistantService.searchKnowledge(query: "进度圈").first?.actions.contains(.openLockScreenAndIsland) == true)

        #expect(CodaAIAssistantService.searchKnowledge(query: "检查更新").first?.id == "updates-repo")
        #expect(CodaAIAssistantService.searchKnowledge(query: "更新源").first?.answer.contains("guaishouxiaoqi/Coda-public") == true)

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

    @Test func releaseRepositoryPointsToCodaPublic() {
        #expect(CodaAIConfig.issueRepository == "guaishouxiaoqi/Coda-public")
        #expect(CodaAIConfig.repositoryURL == "https://github.com/guaishouxiaoqi/Coda-public")
    }
}
