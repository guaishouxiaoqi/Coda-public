import Foundation
import Security
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// MARK: - Pure BYOK / Testing AI Configuration (ZERO Embedded Keys / Proxies / Preset Client Headers)

enum CodaAIConfig {
    static let maxInputChars = 220
    static let maxOutputTokens = 700
    static let requestTimeout: TimeInterval = 20
    static let modelsTimeout: TimeInterval = 15

    static var issueRepository: String { CodaIdentity.releaseRepository }
    static var repositoryURL: String { "https://github.com/\(CodaIdentity.releaseRepository)" }

    /// Normalizes a user-supplied base URL by trimming whitespace, trailing slashes,
    /// and accidentally pasted endpoint suffixes (`/chat/completions`, `/responses`, `/models`).
    nonisolated static func normalizeBaseURL(_ raw: String) -> String {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") { clean.removeLast() }
        guard !clean.isEmpty else { return "" }
        let suffixes = ["/chat/completions", "/responses", "/messages", "/models"]
        let lower = clean.lowercased()
        for suffix in suffixes where lower.hasSuffix(suffix) {
            clean = String(clean.dropLast(suffix.count))
            while clean.hasSuffix("/") { clean.removeLast() }
            break
        }
        return clean
    }

    /// Legacy helper kept for compatibility: returns the normalized Chat Completions endpoint URL.
    nonisolated static func normalizeEndpointURL(_ raw: String) -> String {
        endpointURL(for: raw, path: "/chat/completions")
    }

    /// Appends an API path (`/responses`, `/chat/completions`, `/messages`, `/models`) to a base URL.
    /// Respects bases that already end with `/v1`, `/v1beta`, `/v<n>/openai`, or `/openai`.
    nonisolated static func endpointURL(for rawBaseURL: String, path: String) -> String {
        var trimmed = rawBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return "" }
        let normalizedPath = path.hasPrefix("/") ? path : "/" + path
        if trimmed.lowercased().hasSuffix(normalizedPath.lowercased()) {
            return trimmed
        }
        let base = normalizeBaseURL(rawBaseURL)
        guard !base.isEmpty else { return "" }
        if base.range(of: #"/v\d+[a-z0-9]*(?:/openai)?$"#, options: [.regularExpression, .caseInsensitive]) != nil
            || base.range(of: #"/openai$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return base + normalizedPath
        }
        return base + "/v1" + normalizedPath
    }

    /// Accepts `https://` endpoints, or loopback `http://localhost` / `http://127.0.0.1` / `http://[::1]`.
    nonisolated static func isValidRemoteEndpoint(_ raw: String) -> Bool {
        let base = normalizeBaseURL(raw)
        guard !base.isEmpty,
              let components = URLComponents(string: base),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        if scheme == "https" { return true }
        if scheme == "http", host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]" {
            return true
        }
        return false
    }

    /// Builds an ordered, deduplicated list of valid base URLs (primary first, then fallbacks).
    nonisolated static func orderedValidBaseURLs(primary: String, fallbacks: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in [primary] + fallbacks {
            let normalized = normalizeBaseURL(raw)
            guard !normalized.isEmpty, isValidRemoteEndpoint(normalized) else { continue }
            let key = normalized.lowercased()
            if seen.insert(key).inserted {
                result.append(normalized)
            }
        }
        return result
    }

    /// Returns only custom headers where BOTH name and value are non-empty after trimming
    /// and free of CR/LF characters. Deduplicates case-insensitively (last entry wins).
    /// Zero preset or client-identifying headers are ever injected.
    nonisolated static func sanitizedCustomHeaders(_ headers: [CodaAICustomHeader]) -> [(name: String, value: String)] {
        var order: [String] = []
        var values: [String: (name: String, value: String)] = [:]
        for header in headers {
            let name = header.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = header.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !value.isEmpty else { continue }
            guard !name.contains("\r"), !name.contains("\n"),
                  !value.contains("\r"), !value.contains("\n"),
                  !name.contains(":") else {
                continue
            }
            let key = name.lowercased()
            if values[key] == nil {
                order.append(key)
            }
            values[key] = (name: name, value: value)
        }
        return order.compactMap { values[$0] }
    }
}

// MARK: - API Protocol & Custom Profiles

enum CodaAIAPIProtocol: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case responses
    case chatCompletions
    case anthropicMessages

    nonisolated static let anthropicVersion = "2023-06-01"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "自动"
        case .responses: "Responses API"
        case .chatCompletions: "Chat Completions"
        case .anthropicMessages: "Anthropic Messages"
        }
    }

    var endpointPath: String {
        switch self {
        case .auto, .responses: "/responses"
        case .chatCompletions: "/chat/completions"
        case .anthropicMessages: "/messages"
        }
    }

    /// Execution sequence for a given base URL.
    /// `.auto` tries Responses API first, then falls back to Chat Completions if unsupported.
    nonisolated var attemptSequence: [CodaAIAPIProtocol] {
        switch self {
        case .auto: [.responses, .chatCompletions]
        case .responses: [.responses]
        case .chatCompletions: [.chatCompletions]
        case .anthropicMessages: [.anthropicMessages]
        }
    }
}

struct CodaAIProviderPreset: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let baseURL: String
    let apiProtocol: CodaAIAPIProtocol
    let iconSymbol: String
    let iconText: String?
    let badgeColorRGB: (red: Double, green: Double, blue: Double)
    let suggestedModelPlaceholder: String
    let isCustom: Bool

    static func == (lhs: CodaAIProviderPreset, rhs: CodaAIProviderPreset) -> Bool {
        lhs.id == rhs.id
    }

    var badgeColor: Color {
        Color(red: badgeColorRGB.red, green: badgeColorRGB.green, blue: badgeColorRGB.blue)
    }

    func makeDraftProfile() -> CodaCustomAPIProfile {
        CodaCustomAPIProfile(
            name: isCustom ? "" : name,
            baseURL: baseURL,
            fallbackBaseURLs: [],
            apiProtocol: apiProtocol,
            model: "",
            savedModels: [],
            presetID: isCustom ? nil : id
        )
    }

    nonisolated static let openai = CodaAIProviderPreset(
        id: "openai",
        name: "OpenAI",
        subtitle: "自动：Responses / Chat",
        baseURL: "https://api.openai.com/v1",
        apiProtocol: .auto,
        iconSymbol: "sparkles",
        iconText: nil,
        badgeColorRGB: (0.11, 0.12, 0.14),
        suggestedModelPlaceholder: "例如 gpt-4o-mini",
        isCustom: false
    )

    nonisolated static let anthropic = CodaAIProviderPreset(
        id: "anthropic",
        name: "Anthropic",
        subtitle: "原生 Messages API",
        baseURL: "https://api.anthropic.com/v1",
        apiProtocol: .anthropicMessages,
        iconSymbol: "a.square.fill",
        iconText: "A\\",
        badgeColorRGB: (0.79, 0.44, 0.29),
        suggestedModelPlaceholder: "例如 claude-sonnet-4-20250514",
        isCustom: false
    )

    nonisolated static let deepseek = CodaAIProviderPreset(
        id: "deepseek",
        name: "DeepSeek",
        subtitle: "Chat Completions",
        baseURL: "https://api.deepseek.com/v1",
        apiProtocol: .chatCompletions,
        iconSymbol: "water.waves",
        iconText: nil,
        badgeColorRGB: (0.31, 0.42, 1.00),
        suggestedModelPlaceholder: "例如 deepseek-chat",
        isCustom: false
    )

    nonisolated static let gemini = CodaAIProviderPreset(
        id: "gemini",
        name: "Gemini",
        subtitle: "OpenAI 兼容 · Chat",
        baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
        apiProtocol: .chatCompletions,
        iconSymbol: "sparkle",
        iconText: nil,
        badgeColorRGB: (0.29, 0.50, 0.96),
        suggestedModelPlaceholder: "例如 gemini-2.5-flash",
        isCustom: false
    )

    nonisolated static let openrouter = CodaAIProviderPreset(
        id: "openrouter",
        name: "OpenRouter",
        subtitle: "多模型聚合 · 零预设标头",
        baseURL: "https://openrouter.ai/api/v1",
        apiProtocol: .chatCompletions,
        iconSymbol: "arrow.triangle.branch",
        iconText: nil,
        badgeColorRGB: (0.45, 0.40, 0.94),
        suggestedModelPlaceholder: "例如 openai/gpt-4o-mini",
        isCustom: false
    )

    nonisolated static let siliconflow = CodaAIProviderPreset(
        id: "siliconflow",
        name: "硅基流动 SiliconFlow",
        subtitle: "Chat Completions",
        baseURL: "https://api.siliconflow.cn/v1",
        apiProtocol: .chatCompletions,
        iconSymbol: "cpu",
        iconText: nil,
        badgeColorRGB: (0.06, 0.64, 0.59),
        suggestedModelPlaceholder: "例如 Qwen/Qwen2.5-72B-Instruct",
        isCustom: false
    )

    nonisolated static let custom = CodaAIProviderPreset(
        id: "custom",
        name: "自定义地址",
        subtitle: "兼容网关 · 主备地址 · 请求头",
        baseURL: "",
        apiProtocol: .auto,
        iconSymbol: "server.rack",
        iconText: nil,
        badgeColorRGB: (0.50, 0.52, 0.57),
        suggestedModelPlaceholder: "模型 ID（必填，可手动输入）",
        isCustom: true
    )

    nonisolated static let defaultPresets: [CodaAIProviderPreset] = [
        .openai,
        .anthropic,
        .deepseek,
        .gemini,
        .openrouter,
        .siliconflow,
    ]

    nonisolated static let allPresets: [CodaAIProviderPreset] = defaultPresets + [.custom]

    nonisolated static func preset(for id: String?) -> CodaAIProviderPreset? {
        guard let id, !id.isEmpty else { return nil }
        return allPresets.first(where: { $0.id == id })
    }
}

struct CodaAICustomHeader: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var value: String

    init(id: UUID = UUID(), name: String = "", value: String = "") {
        self.id = id
        self.name = name
        self.value = value
    }

    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct CodaCustomAPIProfile: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var baseURL: String
    var fallbackBaseURLs: [String]
    var apiProtocol: CodaAIAPIProtocol
    var model: String
    var savedModels: [String]
    var presetID: String?

    init(
        id: UUID = UUID(),
        name: String = "",
        baseURL: String = "",
        fallbackBaseURLs: [String] = [],
        apiProtocol: CodaAIAPIProtocol = .auto,
        model: String = "",
        savedModels: [String] = [],
        presetID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.fallbackBaseURLs = fallbackBaseURLs
        self.apiProtocol = apiProtocol
        self.model = model
        self.savedModels = savedModels
        self.presetID = presetID
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let host = URLComponents(string: CodaAIConfig.normalizeBaseURL(baseURL))?.host, !host.isEmpty {
            return host
        }
        return "自定义地址"
    }

    var orderedBaseURLs: [String] {
        CodaAIConfig.orderedValidBaseURLs(primary: baseURL, fallbacks: fallbackBaseURLs)
    }

    var effectiveModels: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for raw in [model] + savedModels {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            if seen.insert(clean).inserted {
                list.append(clean)
            }
        }
        return list
    }

    var hostSummary: String {
        let primaryHost = URLComponents(string: CodaAIConfig.normalizeBaseURL(baseURL))?.host ?? baseURL
        let validFallbackCount = max(0, orderedBaseURLs.count - 1)
        if validFallbackCount > 0 {
            return "\(primaryHost) · +\(validFallbackCount) 备用"
        }
        return primaryHost
    }
}

// MARK: - Backend Preference & Apple Intelligence (FoundationModels) Availability

enum CodaAIBackendPreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case offlineOnly
    case appleIntelligence
    case customBYOK

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .offlineOnly: "离线秒答"
        case .appleIntelligence: "Apple 端侧"
        case .customBYOK: "自定义 API"
        }
    }

    var displayName: String {
        switch self {
        case .offlineOnly: "仅离线知识库秒答"
        case .appleIntelligence: "Apple Intelligence 端侧模型"
        case .customBYOK: "自定义 API 地址"
        }
    }
}

enum AppleIntelligenceAvailability: Equatable, Sendable {
    case available
    case deviceNotEligible
    case appleIntelligenceNotEnabled
    case modelNotReady
    case osTooOld
    case frameworkUnavailable
    case unknown(String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var badgeText: String {
        switch self {
        case .available: "端侧可用"
        case .deviceNotEligible: "设备不支持"
        case .appleIntelligenceNotEnabled: "未启用/受限"
        case .modelNotReady: "模型准备中"
        case .osTooOld: "需 iOS 26+"
        case .frameworkUnavailable: "未含框架"
        case .unknown: "暂不可用"
        }
    }

    var systemImage: String {
        switch self {
        case .available: "checkmark.circle.fill"
        case .deviceNotEligible: "xmark.circle.fill"
        case .appleIntelligenceNotEnabled: "exclamationmark.triangle.fill"
        case .modelNotReady: "clock.fill"
        case .osTooOld: "arrow.up.circle.fill"
        case .frameworkUnavailable: "questionmark.circle.fill"
        case .unknown: "exclamationmark.circle.fill"
        }
    }

    /// Objective, region-aware status explanation.
    /// Does not promise system ChatGPT integration or assume Apple Intelligence can be toggled on in restricted regions.
    var statusMessage: String {
        switch self {
        case .available:
            return "Apple Intelligence 端侧模型（SystemLanguageModel.default）已就绪，回答时会注入当前版本本地知识库上下文。"
        case .deviceNotEligible:
            return "当前设备硬件暂不支持 Apple Intelligence 端侧模型，可改用离线秒答或自填 API Key。"
        case .appleIntelligenceNotEnabled:
            return "当前设备/地区暂不可用 Apple Intelligence（系统返回 appleIntelligenceNotEnabled，国行等地区限制也会落在此状态），可改用离线秒答或自填 API Key。"
        case .modelNotReady:
            return "Apple Intelligence 端侧模型尚未准备就绪（可能正在下载或整理系统资源），请稍后再试，或暂用离线秒答 / 自填 API Key。"
        case .osTooOld:
            return "当前系统版本低于 iOS 26 / macOS 26，不支持 FoundationModels 端侧模型，可改用离线秒答或自填 API Key。"
        case .frameworkUnavailable:
            return "当前构建环境未包含 FoundationModels 框架，可改用离线秒答或自填 API Key。"
        case .unknown(let detail):
            return "当前设备/地区暂不可用 Apple Intelligence（\(detail)），可改用离线秒答或自填 API Key。"
        }
    }
}

enum CodaAIExecutionPlan: Equatable, Sendable {
    case offlineOnly(noticePrefix: String?)
    case appleIntelligence
    case customBYOK(ResolvedAIConnection, fallbackNotice: String?)
}

// MARK: - Keychain Storage (Per-Profile Isolation, Never Exported in Backups!)

enum CodaAIKeychainStore {
    private static let legacyAccount = "custom-api-key"
    private static var service: String { CodaIdentity.keychainService("ai-custom-key") }
    private nonisolated(unsafe) static var testMemoryStore: [String: Data] = [:]

    private static func keyAccount(for profileID: UUID) -> String {
        "api-key.\(profileID.uuidString)"
    }

    private static func headersAccount(for profileID: UUID) -> String {
        "custom-headers.\(profileID.uuidString)"
    }

    // Generic raw read/write/delete helpers scoped to this device's Keychain
    private static func readData(account: String) -> Data? {
        if CodaIdentity.isRunningUnderUnitTests {
            return testMemoryStore[account]
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              !data.isEmpty else { return nil }
        return data
    }

    private static func writeData(_ data: Data?, account: String) {
        guard let data, !data.isEmpty else {
            deleteData(account: account)
            return
        }
        if CodaIdentity.isRunningUnderUnitTests {
            testMemoryStore[account] = data
            return
        }
        deleteData(account: account)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func deleteData(account: String) {
        if CodaIdentity.isRunningUnderUnitTests {
            testMemoryStore.removeValue(forKey: account)
            return
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    // Per-profile API key
    static func loadAPIKey(for profileID: UUID) -> String? {
        guard let data = readData(account: keyAccount(for: profileID)),
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else { return nil }
        return text
    }

    static func saveAPIKey(_ raw: String, for profileID: UUID) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        writeData(clean.isEmpty ? nil : Data(clean.utf8), account: keyAccount(for: profileID))
    }

    static func clearAPIKey(for profileID: UUID) {
        deleteData(account: keyAccount(for: profileID))
    }

    // Per-profile custom headers (only complete name+value entries are stored)
    static func loadHeaders(for profileID: UUID) -> [CodaAICustomHeader] {
        guard let data = readData(account: headersAccount(for: profileID)),
              let decoded = try? JSONDecoder().decode([CodaAICustomHeader].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveHeaders(_ headers: [CodaAICustomHeader], for profileID: UUID) {
        let clean = CodaAIConfig.sanitizedCustomHeaders(headers).map {
            CodaAICustomHeader(name: $0.name, value: $0.value)
        }
        guard !clean.isEmpty, let data = try? JSONEncoder().encode(clean) else {
            clearHeaders(for: profileID)
            return
        }
        writeData(data, account: headersAccount(for: profileID))
    }

    static func clearHeaders(for profileID: UUID) {
        deleteData(account: headersAccount(for: profileID))
    }

    static func clearAllCredentials(for profileID: UUID) {
        clearAPIKey(for: profileID)
        clearHeaders(for: profileID)
    }

    // Legacy single-key helpers (kept for migration from 0.1.34)
    static func load() -> String? {
        guard let data = readData(account: legacyAccount),
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else { return nil }
        return text
    }

    static func save(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        writeData(clean.isEmpty ? nil : Data(clean.utf8), account: legacyAccount)
    }

    static func clear() {
        deleteData(account: legacyAccount)
    }

    #if DEBUG
    static func resetTestMemoryStore() {
        if CodaIdentity.isRunningUnderUnitTests {
            testMemoryStore.removeAll()
        }
    }
    #endif
}

// MARK: - Navigable Action Targets (Aligned with v1.7.4 + 0.1.33/0.1.36 Routes)

enum CodaAIActionID: String, CaseIterable, Codable, Sendable, Identifiable {
    case openHomeAndLibraryDisplay
    case openBottomBarNavigation
    case openLockScreenAndIsland
    case openAboutUpdates
    case openCustomBackground
    case openSongRecognition
    case openLocalSync
    case openListenTogether
    case openAudioStudio
    case openLyricsStage
    case openWidget
    case openRuntimeMode
    case openPlugins
    case openCustomSources
    case openStorage
    case openListeningReport
    case openGitHubIssue
    case openRepository

    var id: String { rawValue }

    var label: String {
        switch self {
        case .openHomeAndLibraryDisplay: "打开首页与音乐库显示（空歌单开关）"
        case .openBottomBarNavigation: "打开底栏与导航（四格一体式底栏）"
        case .openLockScreenAndIsland: "打开锁屏与灵动岛（进度圈）"
        case .openAboutUpdates: "打开关于 Coda（检查更新）"
        case .openCustomBackground: "打开自定义背景（含高斯模糊）"
        case .openSongRecognition: "打开听歌识曲"
        case .openLocalSync: "打开本地同步与备份导入"
        case .openListenTogether: "打开一起听房间"
        case .openAudioStudio: "打开音效 / 升降调 / K 歌"
        case .openLyricsStage: "打开歌词与 Folia 舞台"
        case .openWidget: "打开桌面小组件设置"
        case .openRuntimeMode: "打开运行模式与扩展"
        case .openPlugins: "打开插件管理"
        case .openCustomSources: "打开自定义音源管理"
        case .openStorage: "打开存储与缓存清理"
        case .openListeningReport: "打开听歌报告"
        case .openGitHubIssue: "去 GitHub 提交 Bug / 建议"
        case .openRepository: "打开 Coda-public 仓库主页"
        }
    }

    var systemImage: String {
        switch self {
        case .openHomeAndLibraryDisplay: "eye"
        case .openBottomBarNavigation: "rectangle.bottomhalf.inset.filled"
        case .openLockScreenAndIsland: "circle.dashed"
        case .openAboutUpdates: "arrow.down.circle"
        case .openCustomBackground: "photo.on.rectangle.angled"
        case .openSongRecognition: "waveform.and.mic"
        case .openLocalSync: "externaldrive.badge.timemachine"
        case .openListenTogether: "person.2.wave.2"
        case .openAudioStudio: "slider.vertical.3"
        case .openLyricsStage: "quote.bubble"
        case .openWidget: "rectangle.3.group"
        case .openRuntimeMode: "switch.2"
        case .openPlugins: "puzzlepiece.extension"
        case .openCustomSources: "antenna.radiowaves.left.and.right"
        case .openStorage: "internaldrive"
        case .openListeningReport: "chart.pie"
        case .openGitHubIssue: "exclamationmark.bubble"
        case .openRepository: "chevron.left.forwardslash.chevron.right"
        }
    }
}

// MARK: - Structured Built-In Knowledge Base

struct CodaAIKnowledgeItem: Identifiable, Sendable {
    let id: String
    let title: String
    let answer: String
    let keywords: [String]
    let actions: [CodaAIActionID]
}

struct CodaAIChatMessage: Identifiable, Equatable, Sendable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let isOfflineFallback: Bool
    let actions: [CodaAIActionID]
    let time: Date = Date()
}

struct ResolvedAIConnection: Equatable, Sendable {
    let profileID: UUID?
    let profileName: String
    let baseURLs: [String]
    let endpointURL: String
    let apiProtocol: CodaAIAPIProtocol
    let apiKey: String
    let customHeaders: [CodaAICustomHeader]
    let model: String

    init(
        profileID: UUID? = nil,
        profileName: String = "自定义地址",
        baseURLs: [String] = [],
        endpointURL: String,
        apiProtocol: CodaAIAPIProtocol = .auto,
        apiKey: String,
        customHeaders: [CodaAICustomHeader] = [],
        model: String
    ) {
        self.profileID = profileID
        self.profileName = profileName
        self.baseURLs = baseURLs.isEmpty ? [CodaAIConfig.normalizeBaseURL(endpointURL)] : baseURLs
        self.endpointURL = endpointURL
        self.apiProtocol = apiProtocol
        self.apiKey = apiKey
        self.customHeaders = customHeaders
        self.model = model
    }
}

enum CodaAIConnectionState: Equatable, Sendable {
    case offlineOnly
    case missingAPIKey
    case missingBaseURL
    case missingModel
    case ready(ResolvedAIConnection)

    var canCallRemote: Bool {
        if case .ready = self { return true }
        return false
    }

    var readyConnection: ResolvedAIConnection? {
        if case .ready(let conn) = self { return conn }
        return nil
    }

    var shortStatusText: String {
        switch self {
        case .offlineOnly:
            return "离线知识库秒答（可切 Apple 端侧或添加自定义地址）"
        case .missingAPIKey:
            return "尚未填写 API 密钥（点 ⚙️ 编辑配置）"
        case .missingBaseURL:
            return "尚未填写有效 HTTPS 服务地址，已拦截外部请求（点 ⚙️ 添加）"
        case .missingModel:
            return "尚未填写模型 ID，已拦截外部请求（点 ⚙️ 补全或拉取）"
        case .ready(let conn):
            return "\(conn.profileName) · \(conn.model)"
        }
    }

    var offlineNoticePrefix: String? {
        switch self {
        case .offlineOnly:
            return nil
        case .missingAPIKey:
            return "未填写 API Key，已拦截在线请求并切换离线知识库秒答（点右上角 ⚙️ 填入你自己的 API Key）："
        case .missingBaseURL:
            return "未填写有效的 HTTPS 服务地址（本机调试支持 localhost/127.0.0.1），已拦截在线请求并切换离线知识库秒答："
        case .missingModel:
            return "未填写模型 ID，已拦截在线请求并切换离线知识库秒答（点右上角 ⚙️ 手动填写或拉取模型列表）："
        case .ready:
            return nil
        }
    }
}

enum CodaAIModelsError: LocalizedError, Sendable {
    case invalidBaseURL
    case httpStatus(Int)
    case emptyList
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            return "请先填写有效的 HTTPS 地址（本机调试支持 localhost / 127.0.0.1）。"
        case .httpStatus(let code):
            if code == 401 || code == 403 {
                return "鉴权失败（HTTP \(code)），请检查 API 密钥或自定义请求头。"
            }
            return "拉取模型失败（HTTP \(code)），仍可手动填写模型 ID。"
        case .emptyList:
            return "接口未返回可用模型列表，可手动填写模型 ID。"
        case .network(let message):
            return "连接失败：\(message)"
        }
    }
}

// MARK: - Coda AI Assistant Service (Offline KB + Optional FoundationModels + Multi-Profile Custom API)

@MainActor
final class CodaAIAssistantService: ObservableObject {
    static let shared = CodaAIAssistantService()

    private enum Keys {
        static let customBaseURL = "coda.ai.customBaseURL"
        static let customModel = "coda.ai.customModel"
        static let customProfiles = "coda.ai.customProfiles"
        static let activeProfileID = "coda.ai.activeProfileID"
        static let backendPreference = "coda.ai.backendPreference"
    }

    nonisolated static let hotQuestions: [String] = [
        "自动隐藏 0 首空歌单怎么开？",
        "灵动岛进度圈怎么开？",
        "底栏样式怎么切换？",
        "Apple Intelligence 端侧怎么用？",
        "怎么检查更新？",
        "自定义背景怎么开？",
    ]

    nonisolated static let knowledgeBase: [CodaAIKnowledgeItem] = [
        CodaAIKnowledgeItem(
            id: "empty-playlists",
            title: "自动隐藏 0 首空歌单",
            answer: "在音乐库点「管理歌单与分区显示」→「分区显示」，开启「自动隐藏 0 首空歌单」即可（也可从「设置 → 账号与音乐库 → 首页与音乐库显示」进入管理面板）。开启后仅在音乐库首页、单平台歌单页与侧边栏收起 0 首空歌单并更新计数，不会删除任何账号歌单；管理列表中仍保留并标注「已自动隐藏」，随时可关闭恢复。",
            keywords: ["空歌单", "0首", "0 首", "自动隐藏", "管理歌单", "分区显示", "隐藏歌单", "音乐库显示"],
            actions: [.openHomeAndLibraryDisplay]
        ),
        CodaAIKnowledgeItem(
            id: "bottom-bar",
            title: "底部导航栏样式（四格一体式底栏）",
            answer: "当前默认采用「Apple Music 一体式底栏（主页 / 广播 / 资料库 / 搜索）」。可在「设置 → 外观与显示 → 底栏与导航」切换为「系统原生底栏」或「Safari 极简胶囊底栏」，并可按需开启底栏实时歌词；历史旧版底栏设置会自动迁移到四格一体式底栏。",
            keywords: ["底栏", "底部导航", "导航栏", "一体式底栏", "四格底栏", "safari", "胶囊", "原生底栏", "资料库", "广播"],
            actions: [.openBottomBarNavigation]
        ),
        CodaAIKnowledgeItem(
            id: "dynamic-island-ring",
            title: "仅前台灵动岛进度圈与锁屏封面",
            answer: "在「设置 → 设备与车载 → 锁屏与灵动岛」开启「灵动岛进度圈」即可。本版本仅在 Coda 前台播放时于灵动岛外围绘制进度环（支持滑动灵动岛区域切换隐藏播放内容），暂停、切到后台或关闭开关立即隐藏，不创建任何后台或锁屏实时活动；同页也可开启锁屏全屏封面（iOS 26+）与锁屏文字歌词。",
            keywords: ["灵动岛", "进度圈", "进度环", "前台", "锁屏", "动态封面", "锁屏歌词", "carplay", "车载", "蓝牙", "耳机"],
            actions: [.openLockScreenAndIsland]
        ),
        CodaAIKnowledgeItem(
            id: "updates-repo",
            title: "检查更新与更新源（guaishouxiaoqi/Coda-public）",
            answer: "在「设置 → 存储与系统 → 关于 Coda」可手动检查更新或开关自动检查。当前版本更新源固定指向 guaishouxiaoqi/Coda-public；若该仓库暂未发布 GitHub Release，会友好提示「暂无已发布版本」而非报错。",
            keywords: ["更新", "检查更新", "更新源", "新版本", "release", "404", "coda-public", "版本"],
            actions: [.openAboutUpdates, .openRepository]
        ),
        CodaAIKnowledgeItem(
            id: "custom-bg",
            title: "自定义背景与高斯模糊",
            answer: "在「设置 → 外观与显示 → 自定义背景」开启开关并选图即可，下方可直接调节透明度、高斯模糊强度、缩放与位置，主界面会实时生效；如文字不够清晰，可适当降低透明度或提高模糊度。",
            keywords: ["自定义背景", "壁纸", "背景图", "高斯模糊", "模糊", "透明度", "换背景", "相册"],
            actions: [.openCustomBackground]
        ),
        CodaAIKnowledgeItem(
            id: "song-recognition",
            title: "听歌识曲",
            answer: "App 内置双引擎听歌识曲（网易云声纹 + Apple Shazam 并行），支持外放与哼唱识别。点搜索页右侧麦克风图标或下方按钮即可立即开始识别。",
            keywords: ["听歌识曲", "识曲", "识别歌曲", "哼唱", "shazam", "麦克风", "听音辨曲"],
            actions: [.openSongRecognition]
        ),
        CodaAIKnowledgeItem(
            id: "local-sync",
            title: "本地同步与免重登迁移",
            answer: "打开「设置 → 账号与音乐库 → 本地同步与备份」，点「导出到本地文件夹」或导出单个备份文件（.codabackup），再在新装 App 里导入即可恢复账号登录、设置、歌单与听歌记录。请注意：你自填的 AI API 密钥与自定义请求头仅存放在本机系统钥匙串中，绝不会随备份导出。",
            keywords: ["本地同步", "icloud", "同步", "备份", "导入", "导出", "换机", "重装", "免登录", "livecontainer", "转移数据", "迁移"],
            actions: [.openLocalSync]
        ),
        CodaAIKnowledgeItem(
            id: "listen-together",
            title: "一起听房间",
            answer: "支持与朋友通过局域网直连（Bonjour 自动发现）或远程 Relay 建房实时同步切歌、进度与聊天，跨平台互通。点击下方按钮可直接打开一起听房间面板。",
            keywords: ["一起听", "同步听歌", "房间", "联机", "好友", "远程", "局域网"],
            actions: [.openListenTogether]
        ),
        CodaAIKnowledgeItem(
            id: "widgets",
            title: "桌面小组件（小 / 中 / 大号 & iPad）",
            answer: "在 iPhone / iPad「设置 → 外观与显示 → 桌面小组件」可配置融色模式/方形封面、黑胶转动速度与实时歌词显示。长按桌面添加 Coda 小组件即可；侧载签名时请勿移除嵌入的 Widget 扩展。",
            keywords: ["小组件", "桌面组件", "widget", "大号组件", "黑胶", "转动", "ipad"],
            actions: [.openWidget]
        ),
        CodaAIKnowledgeItem(
            id: "lyrics-folia",
            title: "Folia 动态歌词与自定义字体",
            answer: "在「设置 → 歌词与舞台」可开启 Folia 动态歌词舞台、调整自动全屏时间、导入本地 .ttf / .otf / .ttc 字体，还支持长按歌词多选生成分享卡片。",
            keywords: ["歌词", "folia", "动态歌词", "舞台", "字体", "逐字", "翻译", "分享卡片", "自动全屏"],
            actions: [.openLyricsStage]
        ),
        CodaAIKnowledgeItem(
            id: "audio-studio",
            title: "EQ 音效、升降调、AI 分轨与 K 歌",
            answer: "在「设置 → 音效与调音」或播放页快捷入口可开启音效预设、10 段 EQ、半音升降调/变速补偿、在线/本地 AI 伴奏分轨与 K 歌功能。",
            keywords: ["音效", "eq", "均衡器", "升降调", "变速", "k歌", "伴奏", "分轨", "ai分轨", "低音", "环绕"],
            actions: [.openAudioStudio]
        ),
        CodaAIKnowledgeItem(
            id: "listening-report",
            title: "听歌报告（全部 / 本机 / 云端）",
            answer: "在「听歌报告」页面可切换「全部 / 本机 / 云端」三维度时长统计与筛选，并支持导入历史记录辅助跨平台漫游。",
            keywords: ["听歌报告", "时长", "统计", "云端", "本机", "全部", "导入历史", "常听歌手"],
            actions: [.openListeningReport]
        ),
        CodaAIKnowledgeItem(
            id: "plugins-sources",
            title: "插件与自定义音源管理",
            answer: "公开版不含任何内置音源与插件。可在「设置 → 音源与插件 → 插件管理」导入插件或添加插件源，在「自定义音源管理」配置音源、测速排序与未命中回退原平台。",
            keywords: ["插件", "音源", "自定义源", "codaplugin", "403", "token", "测速", "回退", "无损", "音质"],
            actions: [.openPlugins, .openCustomSources]
        ),
        CodaAIKnowledgeItem(
            id: "storage-export",
            title: "缓存空间上限与下载清理",
            answer: "在「设置 → 存储与系统 → 存储空间与缓存清理」可查看占用、设置缓存上限，并支持跨平台音频缓存与下载复用、批量「缓存转本地」与导出。",
            keywords: ["缓存", "下载", "导出", "存储", "空间", "清理", "离线", "mp3", "flac"],
            actions: [.openStorage]
        ),
        CodaAIKnowledgeItem(
            id: "runtime-mode",
            title: "运行模式、扩展开关与轻量省电模式",
            answer: "在「设置 → 存储与系统 → 运行模式与扩展」可集中管理扩展功能开关（无间隙、AutoMix、MV、高潮速听连播、聚合漫游等）；也可在「存储与系统」直接开启「轻量省电模式」降低动态封面与高刷耗电。",
            keywords: ["开关", "功能开关", "运行模式", "扩展", "纯净原版", "mv", "高潮", "速听", "无间隙", "automix", "省电", "发热", "卡顿", "漫游", "自动播放"],
            actions: [.openRuntimeMode]
        ),
        CodaAIKnowledgeItem(
            id: "comments-search",
            title: "评论页切歌刷新与搜索分类卡",
            answer: "从播放页切回列表再切换新歌曲后重新打开评论页，评论列表已按当前播放歌曲自动刷新；搜索页保留双列彩色分类卡与常驻「用户」搜索分类，可从顶部搜索栏直接检索歌曲、歌单、歌词与用户。",
            keywords: ["评论", "评论空白", "切歌", "搜索", "分类卡", "搜索页", "用户分类"],
            actions: [.openAboutUpdates]
        ),
        CodaAIKnowledgeItem(
            id: "ai-byok",
            title: "Coda AI 助手（离线秒答 / Apple 端侧 / 自定义 API）",
            answer: "本版本支持三种可选问答后端：① 纯离线知识库秒答；② Apple Intelligence 端侧模型（仅检测和调用系统 FoundationModels 的 SystemLanguageModel.default，不调用系统内置 ChatGPT 扩展；国行等地区限制可能返回暂不可用，届时自动降级到自定义 API 或离线秒答）；③ API 提供商（点「添加提供商」可从 OpenAI、Anthropic 原生 Messages、DeepSeek、Gemini、OpenRouter、硅基流动预设或自定义地址中选择，支持多套配置、主备地址、自动/Responses/Chat/Anthropic 协议、/models 拉取搜索勾选、可选密钥与多条自定义请求头，全部敏感值仅存本机系统钥匙串且不附加任何预设来源或会话标头）。可在「设置 → 存储与系统 → 在推荐页显示 AI 入口」（默认关闭）开启推荐页入口。",
            keywords: ["ai", "ai 入口", "ai入口", "ai 开关", "ai开关", "推荐页 ai", "推荐页ai", "apple intelligence", "foundationmodels", "端侧", "端侧模型", "ai可用性", "byok", "api key", "apikey", "钥匙串", "key", "接口", "模型", "离线", "隐私", "免费次数", "自定义地址", "添加提供商", "预设", "openai", "anthropic", "deepseek", "gemini", "openrouter", "硅基流动", "备用地址", "请求头"],
            actions: []
        ),
        CodaAIKnowledgeItem(
            id: "bug-feedback",
            title: "反馈 Bug、闪退或提新功能建议",
            answer: "遇到 Bug、闪退或有功能建议，可前往当前更新仓库 guaishouxiaoqi/Coda-public 的 GitHub Issues 提交反馈，也欢迎打开仓库主页查看版本动态与源码。",
            keywords: ["bug", "报错", "闪退", "崩溃", "问题", "建议", "新功能", "加功能", "反馈", "github", "issue", "提交", "仓库"],
            actions: [.openGitHubIssue, .openRepository]
        ),
    ]

    nonisolated static let systemPrompt: String = """
    你是「Coda AI 助手」，本音乐客户端内置的产品知识库客服。
    严格规则：
    1. 只回答与本 App（基于 v1.7.4 + 0.1.36 自有维护分支）功能、设置路径、开关、排查和换机备份相关的问题。
    2. 遇到无关闲聊、写代码、数学题或新闻，礼貌拒绝并引导回 App 使用问题。
    3. 回复清晰简洁、直接给真实操作路径，不超过 180 个汉字；绝不要提及已移除的「Apple Music 滚动收缩底栏」或旧版免费额度。
    4. 若对应可直达页面，请在末尾附带 1～2 个标签：[ACTION:openHomeAndLibraryDisplay] [ACTION:openBottomBarNavigation] [ACTION:openLockScreenAndIsland] [ACTION:openAboutUpdates] [ACTION:openCustomBackground] [ACTION:openSongRecognition] [ACTION:openLocalSync] [ACTION:openListenTogether] [ACTION:openAudioStudio] [ACTION:openLyricsStage] [ACTION:openWidget] [ACTION:openRuntimeMode] [ACTION:openPlugins] [ACTION:openCustomSources] [ACTION:openStorage] [ACTION:openListeningReport] [ACTION:openGitHubIssue] [ACTION:openRepository]。
    """

    @Published var isSheetPresented = false
    @Published var messages: [CodaAIChatMessage] = []
    @Published var isAsking = false
    @Published var activeStatusText: String = "正在思考…"
    @Published var customProfiles: [CodaCustomAPIProfile] = []
    @Published var activeProfileID: UUID?
    @Published var backendPreference: CodaAIBackendPreference = .offlineOnly {
        didSet {
            defaults.set(backendPreference.rawValue, forKey: Keys.backendPreference)
            if backendPreference == .appleIntelligence {
                refreshAppleIntelligenceAvailability()
            }
        }
    }
    @Published private(set) var appleAvailability: AppleIntelligenceAvailability = .frameworkUnavailable

    private let defaults: UserDefaults

    /// Ephemeral session with zero automatic additional headers so test calls never leak extra client identifiers.
    private static let neutralSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = [:]
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    var activeProfile: CodaCustomAPIProfile? {
        if let activeProfileID, let match = customProfiles.first(where: { $0.id == activeProfileID }) {
            return match
        }
        return customProfiles.first
    }

    var customBaseURL: String { activeProfile?.baseURL ?? "" }
    var customModel: String { activeProfile?.model ?? "" }
    var hasCustomAPIKey: Bool {
        guard let id = activeProfile?.id else { return false }
        return CodaAIKeychainStore.loadAPIKey(for: id) != nil
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.customProfiles),
           let decoded = try? JSONDecoder().decode([CodaCustomAPIProfile].self, from: data) {
            self.customProfiles = decoded
        } else {
            self.customProfiles = []
        }

        if let rawID = defaults.string(forKey: Keys.activeProfileID),
           let uuid = UUID(uuidString: rawID),
           self.customProfiles.contains(where: { $0.id == uuid }) {
            self.activeProfileID = uuid
        } else {
            self.activeProfileID = self.customProfiles.first?.id
        }

        // Smooth one-time migration from 0.1.34 single-endpoint fields
        migrateLegacyConfigIfNeeded()

        if let rawPref = defaults.string(forKey: Keys.backendPreference),
           let pref = CodaAIBackendPreference(rawValue: rawPref) {
            self.backendPreference = pref
        } else {
            self.backendPreference = .offlineOnly
        }
        self.appleAvailability = Self.checkAppleIntelligenceAvailability()
    }

    private func migrateLegacyConfigIfNeeded() {
        guard customProfiles.isEmpty else { return }
        let legacyBase = (defaults.string(forKey: Keys.customBaseURL) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let legacyModel = (defaults.string(forKey: Keys.customModel) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let legacyKey = CodaAIKeychainStore.load()
        guard !legacyBase.isEmpty || !legacyModel.isEmpty || (legacyKey != nil) else { return }

        let migrated = CodaCustomAPIProfile(
            name: "",
            baseURL: legacyBase,
            fallbackBaseURLs: [],
            apiProtocol: .auto,
            model: legacyModel,
            savedModels: legacyModel.isEmpty ? [] : [legacyModel]
        )
        if let legacyKey, !legacyKey.isEmpty {
            CodaAIKeychainStore.saveAPIKey(legacyKey, for: migrated.id)
        }
        customProfiles = [migrated]
        activeProfileID = migrated.id
        persistProfiles()
        defaults.removeObject(forKey: Keys.customBaseURL)
        defaults.removeObject(forKey: Keys.customModel)
        CodaAIKeychainStore.clear()
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(customProfiles) {
            defaults.set(data, forKey: Keys.customProfiles)
        } else {
            defaults.removeObject(forKey: Keys.customProfiles)
        }
        if let activeProfileID {
            defaults.set(activeProfileID.uuidString, forKey: Keys.activeProfileID)
        } else {
            defaults.removeObject(forKey: Keys.activeProfileID)
        }
    }

    // MARK: - Profile Management

    @discardableResult
    func upsertProfile(
        _ profile: CodaCustomAPIProfile,
        apiKeyDraft: String,
        clearExistingAPIKey: Bool = false,
        customHeaders: [CodaAICustomHeader],
        makeActive: Bool = true
    ) -> CodaCustomAPIProfile {
        let normalizedBase = CodaAIConfig.normalizeBaseURL(profile.baseURL)
        let normalizedFallbacks = profile.fallbackBaseURLs
            .map { CodaAIConfig.normalizeBaseURL($0) }
            .filter { !$0.isEmpty }
        let cleanModel = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleanSaved = profile.savedModels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !cleanModel.isEmpty && !cleanSaved.contains(cleanModel) {
            cleanSaved.insert(cleanModel, at: 0)
        }
        let cleanProfile = CodaCustomAPIProfile(
            id: profile.id,
            name: profile.name.trimmingCharacters(in: .whitespacesAndNewlines),
            baseURL: normalizedBase,
            fallbackBaseURLs: normalizedFallbacks,
            apiProtocol: profile.apiProtocol,
            model: cleanModel,
            savedModels: Array(NSOrderedSet(array: cleanSaved)) as? [String] ?? cleanSaved,
            presetID: profile.presetID
        )

        if let idx = customProfiles.firstIndex(where: { $0.id == cleanProfile.id }) {
            customProfiles[idx] = cleanProfile
        } else {
            customProfiles.append(cleanProfile)
        }

        let trimmedKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if clearExistingAPIKey {
            CodaAIKeychainStore.clearAPIKey(for: cleanProfile.id)
        } else if !trimmedKey.isEmpty {
            CodaAIKeychainStore.saveAPIKey(trimmedKey, for: cleanProfile.id)
        }

        CodaAIKeychainStore.saveHeaders(customHeaders, for: cleanProfile.id)

        if makeActive || activeProfileID == nil {
            activeProfileID = cleanProfile.id
        }
        persistProfiles()

        if !cleanProfile.orderedBaseURLs.isEmpty && !cleanProfile.model.isEmpty && backendPreference == .offlineOnly {
            backendPreference = .customBYOK
        }
        return cleanProfile
    }

    func selectProfile(_ id: UUID) {
        guard customProfiles.contains(where: { $0.id == id }) else { return }
        activeProfileID = id
        persistProfiles()
        if backendPreference != .customBYOK {
            backendPreference = .customBYOK
        }
    }

    func updateActiveProfileModel(_ model: String) {
        let clean = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              let id = activeProfile?.id,
              let idx = customProfiles.firstIndex(where: { $0.id == id }) else { return }
        customProfiles[idx].model = clean
        if !customProfiles[idx].savedModels.contains(clean) {
            customProfiles[idx].savedModels.insert(clean, at: 0)
        }
        persistProfiles()
    }

    func deleteProfile(_ id: UUID) {
        customProfiles.removeAll { $0.id == id }
        CodaAIKeychainStore.clearAllCredentials(for: id)
        if activeProfileID == id {
            activeProfileID = customProfiles.first?.id
        }
        persistProfiles()
        if customProfiles.isEmpty && backendPreference == .customBYOK {
            backendPreference = .offlineOnly
        }
    }

    func clearAllCustomProfiles() {
        for profile in customProfiles {
            CodaAIKeychainStore.clearAllCredentials(for: profile.id)
        }
        customProfiles.removeAll()
        activeProfileID = nil
        persistProfiles()
        if backendPreference == .customBYOK {
            backendPreference = .offlineOnly
        }
    }

    func apiKeyExists(for profileID: UUID) -> Bool {
        CodaAIKeychainStore.loadAPIKey(for: profileID) != nil
    }

    func customHeaderCount(for profileID: UUID) -> Int {
        CodaAIKeychainStore.loadHeaders(for: profileID).count
    }

    func loadAPIKey(for profileID: UUID) -> String? {
        CodaAIKeychainStore.loadAPIKey(for: profileID)
    }

    func loadHeaders(for profileID: UUID) -> [CodaAICustomHeader] {
        CodaAIKeychainStore.loadHeaders(for: profileID)
    }

    // Legacy single-profile convenience wrappers
    @discardableResult
    func saveCustomConfig(baseURL: String, apiKey: String, model: String) -> CodaAIConnectionState {
        let existingID = activeProfile?.id ?? UUID()
        let profile = CodaCustomAPIProfile(
            id: existingID,
            name: activeProfile?.name ?? "",
            baseURL: baseURL,
            fallbackBaseURLs: activeProfile?.fallbackBaseURLs ?? [],
            apiProtocol: activeProfile?.apiProtocol ?? .auto,
            model: model,
            savedModels: activeProfile?.savedModels ?? []
        )
        upsertProfile(
            profile,
            apiKeyDraft: apiKey,
            customHeaders: CodaAIKeychainStore.loadHeaders(for: existingID),
            makeActive: true
        )
        return connectionState
    }

    func clearCustomConfig() {
        clearAllCustomProfiles()
    }

    // MARK: - Live Apple Intelligence Availability Check

    nonisolated static func checkAppleIntelligenceAvailability() -> AppleIntelligenceAvailability {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return .deviceNotEligible
                case .appleIntelligenceNotEnabled:
                    return .appleIntelligenceNotEnabled
                case .modelNotReady:
                    return .modelNotReady
                @unknown default:
                    return .unknown(String(describing: reason))
                }
            }
        } else {
            return .osTooOld
        }
        #else
        return .frameworkUnavailable
        #endif
    }

    @discardableResult
    func refreshAppleIntelligenceAvailability() -> AppleIntelligenceAvailability {
        let latest = Self.checkAppleIntelligenceAvailability()
        appleAvailability = latest
        return latest
    }

    // MARK: - Execution Plan & Connection Resolution

    /// Legacy validator kept for compatibility with callers expecting strict key validation.
    nonisolated static func resolveConnectionState(
        customBaseURL: String,
        customAPIKey: String?,
        customModel: String
    ) -> CodaAIConnectionState {
        let trimmedBase = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = customAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedModel = customModel.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedBase.isEmpty && trimmedKey.isEmpty && trimmedModel.isEmpty {
            return .offlineOnly
        }
        guard !trimmedKey.isEmpty else {
            return .missingAPIKey
        }
        let normalizedURL = CodaAIConfig.normalizeEndpointURL(trimmedBase)
        guard !normalizedURL.isEmpty, CodaAIConfig.isValidRemoteEndpoint(trimmedBase) else {
            return .missingBaseURL
        }
        guard !trimmedModel.isEmpty else {
            return .missingModel
        }
        return .ready(
            ResolvedAIConnection(
                endpointURL: normalizedURL,
                apiKey: trimmedKey,
                model: trimmedModel
            )
        )
    }

    /// Resolves a `CodaCustomAPIProfile` (API key is optional for local/testing gateways).
    nonisolated static func resolveConnectionState(
        profile: CodaCustomAPIProfile?,
        apiKey: String?,
        customHeaders: [CodaAICustomHeader]
    ) -> CodaAIConnectionState {
        guard let profile else { return .offlineOnly }
        let validBases = profile.orderedBaseURLs
        let trimmedModel = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if profile.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && trimmedModel.isEmpty {
            return .offlineOnly
        }
        guard let primary = validBases.first else {
            return .missingBaseURL
        }
        guard !trimmedModel.isEmpty else {
            return .missingModel
        }
        let sanitizedHeaders = CodaAIConfig.sanitizedCustomHeaders(customHeaders).map {
            CodaAICustomHeader(name: $0.name, value: $0.value)
        }
        let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let firstProto = profile.apiProtocol.attemptSequence.first ?? .responses
        return .ready(
            ResolvedAIConnection(
                profileID: profile.id,
                profileName: profile.displayName,
                baseURLs: validBases,
                endpointURL: CodaAIConfig.endpointURL(for: primary, path: firstProto.endpointPath),
                apiProtocol: profile.apiProtocol,
                apiKey: cleanKey,
                customHeaders: sanitizedHeaders,
                model: trimmedModel
            )
        )
    }

    nonisolated static func resolveExecutionPlan(
        preference: CodaAIBackendPreference,
        appleAvailability: AppleIntelligenceAvailability,
        byokState: CodaAIConnectionState
    ) -> CodaAIExecutionPlan {
        switch preference {
        case .offlineOnly:
            return .offlineOnly(noticePrefix: nil)
        case .appleIntelligence:
            if appleAvailability.isAvailable {
                return .appleIntelligence
            }
            if let conn = byokState.readyConnection {
                return .customBYOK(
                    conn,
                    fallbackNotice: "\(appleAvailability.statusMessage) 已自动切换至你配置的自定义 API 回答："
                )
            }
            return .offlineOnly(
                noticePrefix: "\(appleAvailability.statusMessage) 已自动切换离线知识库秒答："
            )
        case .customBYOK:
            if let conn = byokState.readyConnection {
                return .customBYOK(conn, fallbackNotice: nil)
            }
            let notice = byokState.offlineNoticePrefix
                ?? "尚未填写完整的自定义 API 配置（有效服务地址与模型 ID），已拦截在线请求并切换离线知识库秒答："
            return .offlineOnly(noticePrefix: notice)
        }
    }

    var connectionState: CodaAIConnectionState {
        guard let profile = activeProfile else { return .offlineOnly }
        return Self.resolveConnectionState(
            profile: profile,
            apiKey: CodaAIKeychainStore.loadAPIKey(for: profile.id),
            customHeaders: CodaAIKeychainStore.loadHeaders(for: profile.id)
        )
    }

    var headerStatusText: String {
        switch backendPreference {
        case .offlineOnly:
            return "离线知识库秒答（不联网）"
        case .appleIntelligence:
            if appleAvailability.isAvailable {
                return "Apple 端侧模型已就绪"
            }
            if connectionState.canCallRemote {
                return "端侧\(appleAvailability.badgeText) · 自动回退自定义 API"
            }
            return "端侧\(appleAvailability.badgeText) · 自动回退离线"
        case .customBYOK:
            return connectionState.shortStatusText
        }
    }

    var settingsTrailingBadge: String {
        switch backendPreference {
        case .offlineOnly:
            return "离线秒答"
        case .appleIntelligence:
            if appleAvailability.isAvailable { return "端侧AI" }
            return connectionState.canCallRemote ? "端侧→API" : "端侧(降级)"
        case .customBYOK:
            return connectionState.canCallRemote ? "自定义API" : "离线秒答"
        }
    }

    // MARK: - Neutral Request Builders (Zero Preset Client Headers)

    /// Builds a `GET /models` request.
    /// Anthropic Messages uses official `x-api-key` + `anthropic-version`; other protocols use optional `Authorization: Bearer`.
    /// Zero preset tracking or client-identifying headers are attached.
    nonisolated static func buildModelsRequest(
        baseURL: String,
        apiProtocol: CodaAIAPIProtocol = .auto,
        apiKey: String?,
        customHeaders: [CodaAICustomHeader]
    ) -> URLRequest? {
        guard CodaAIConfig.isValidRemoteEndpoint(baseURL) else { return nil }
        let urlString = CodaAIConfig.endpointURL(for: baseURL, path: "/models")
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: CodaAIConfig.modelsTimeout)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        applyUserAuthAndHeaders(to: &req, apiProtocol: apiProtocol, apiKey: apiKey, customHeaders: customHeaders)
        return req
    }

    /// Builds a chat request for Responses API, Chat Completions, or native Anthropic Messages API.
    /// Zero preset client-identifying headers are attached.
    nonisolated static func buildChatRequest(
        baseURL: String,
        apiProtocol: CodaAIAPIProtocol,
        apiKey: String?,
        customHeaders: [CodaAICustomHeader],
        model: String,
        question: String,
        context: String,
        platformName: String
    ) -> URLRequest? {
        guard CodaAIConfig.isValidRemoteEndpoint(baseURL) else { return nil }
        let effectiveProto: CodaAIAPIProtocol = (apiProtocol == .auto) ? .responses : apiProtocol
        let urlString = CodaAIConfig.endpointURL(for: baseURL, path: effectiveProto.endpointPath)
        guard let url = URL(string: urlString) else { return nil }

        var req = URLRequest(url: url, timeoutInterval: CodaAIConfig.requestTimeout)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyUserAuthAndHeaders(to: &req, apiProtocol: effectiveProto, apiKey: apiKey, customHeaders: customHeaders)

        let userPrompt = "客户端平台：\(platformName)\n内置知识参考：\n\(context)\n\n用户问题：\(question)"
        let payload: [String: Any]
        if effectiveProto == .responses {
            payload = [
                "model": model,
                "instructions": Self.systemPrompt,
                "input": userPrompt,
                "max_output_tokens": CodaAIConfig.maxOutputTokens,
            ]
        } else if effectiveProto == .anthropicMessages {
            payload = [
                "model": model,
                "max_tokens": CodaAIConfig.maxOutputTokens,
                "system": Self.systemPrompt,
                "messages": [
                    ["role": "user", "content": userPrompt],
                ],
            ]
        } else {
            payload = [
                "model": model,
                "temperature": 0.3,
                "max_tokens": CodaAIConfig.maxOutputTokens,
                "messages": [
                    ["role": "system", "content": Self.systemPrompt],
                    ["role": "user", "content": userPrompt],
                ],
            ]
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        return req
    }

    nonisolated private static func applyUserAuthAndHeaders(
        to request: inout URLRequest,
        apiProtocol: CodaAIAPIProtocol,
        apiKey: String?,
        customHeaders: [CodaAICustomHeader]
    ) {
        let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if apiProtocol == .anthropicMessages {
            if !cleanKey.isEmpty {
                request.setValue(cleanKey, forHTTPHeaderField: "x-api-key")
            }
            request.setValue(CodaAIAPIProtocol.anthropicVersion, forHTTPHeaderField: "anthropic-version")
        } else if !cleanKey.isEmpty {
            request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }
        for header in CodaAIConfig.sanitizedCustomHeaders(customHeaders) {
            request.setValue(header.value, forHTTPHeaderField: header.name)
        }
    }

    nonisolated static func shouldFallbackToChatCompletions(statusCode: Int) -> Bool {
        [400, 404, 405, 422, 501].contains(statusCode)
    }

    nonisolated static func shouldTryNextBaseURL(statusCode: Int) -> Bool {
        statusCode != 401 && statusCode != 403
    }

    nonisolated static func parseDiscoveredModels(from data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var ids: [String] = []
        if let dict = root as? [String: Any] {
            if let dataArr = dict["data"] as? [[String: Any]] {
                for item in dataArr {
                    if let id = item["id"] as? String { ids.append(id) }
                }
            } else if let modelsArr = dict["models"] as? [[String: Any]] {
                for item in modelsArr {
                    if let id = (item["id"] as? String) ?? (item["name"] as? String) {
                        ids.append(id)
                    }
                }
            } else if let stringArr = dict["models"] as? [String] {
                ids.append(contentsOf: stringArr)
            }
        } else if let arr = root as? [[String: Any]] {
            for item in arr {
                if let id = item["id"] as? String { ids.append(id) }
            }
        }
        var seen = Set<String>()
        return ids
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    nonisolated static func parseResponseText(from data: Data, apiProtocol: CodaAIAPIProtocol) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if apiProtocol == .anthropicMessages {
            if let blocks = json["content"] as? [[String: Any]] {
                let parts = blocks.compactMap { block -> String? in
                    if let type = block["type"] as? String, type != "text" {
                        return nil
                    }
                    guard let text = block["text"] as? String else { return nil }
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
                let joined = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return joined.isEmpty ? nil : joined
            }
            return nil
        }
        if apiProtocol != .chatCompletions {
            if let direct = json["output_text"] as? String, !direct.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return direct.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let outputs = json["output"] as? [[String: Any]] {
                var parts: [String] = []
                for item in outputs {
                    if let contents = item["content"] as? [[String: Any]] {
                        for block in contents {
                            if let text = block["text"] as? String, !text.isEmpty {
                                parts.append(text)
                            }
                        }
                    } else if let text = item["text"] as? String, !text.isEmpty {
                        parts.append(text)
                    }
                }
                let joined = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !joined.isEmpty { return joined }
            }
            if apiProtocol == .responses { return nil }
        }

        if let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any] {
            if let text = msg["content"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let blocks = msg["content"] as? [[String: Any]] {
                let joined = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !joined.isEmpty { return joined }
            }
        }
        return nil
    }

    // MARK: - Live /models Discovery

    static func fetchModels(
        baseURL: String,
        fallbackBaseURLs: [String] = [],
        apiProtocol: CodaAIAPIProtocol = .auto,
        apiKey: String?,
        customHeaders: [CodaAICustomHeader]
    ) async throws -> [String] {
        let bases = CodaAIConfig.orderedValidBaseURLs(primary: baseURL, fallbacks: fallbackBaseURLs)
        guard !bases.isEmpty else { throw CodaAIModelsError.invalidBaseURL }

        var lastError: CodaAIModelsError = .invalidBaseURL
        for base in bases {
            guard let req = buildModelsRequest(baseURL: base, apiProtocol: apiProtocol, apiKey: apiKey, customHeaders: customHeaders) else {
                continue
            }
            do {
                let (data, response) = try await neutralSession.data(for: req)
                guard let http = response as? HTTPURLResponse else {
                    lastError = .network("响应格式无效")
                    continue
                }
                guard (200...299).contains(http.statusCode) else {
                    lastError = .httpStatus(http.statusCode)
                    if !shouldTryNextBaseURL(statusCode: http.statusCode) {
                        throw lastError
                    }
                    continue
                }
                let models = parseDiscoveredModels(from: data)
                guard !models.isEmpty else {
                    lastError = .emptyList
                    continue
                }
                return models
            } catch let err as CodaAIModelsError {
                throw err
            } catch {
                lastError = .network(error.localizedDescription)
            }
        }
        throw lastError
    }

    // MARK: - Pure Knowledge Search & Action Tag Parser

    nonisolated static func searchKnowledge(query: String, limit: Int = 3) -> [CodaAIKnowledgeItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        let scored = knowledgeBase.compactMap { item -> (item: CodaAIKnowledgeItem, score: Int)? in
            var score = 0
            let titleLower = item.title.lowercased()
            if titleLower.contains(q) { score += 12 }
            for kw in item.keywords {
                let k = kw.lowercased()
                if q.contains(k) { score += 8 }
                else if k.contains(q) && q.count >= 2 { score += 5 }
            }
            if score == 0 && item.answer.lowercased().contains(q) && q.count >= 2 {
                score += 3
            }
            return score > 0 ? (item, score) : nil
        }
        return scored
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map(\.item)
    }

    nonisolated static func parseActions(from raw: String) -> (cleanText: String, actions: [CodaAIActionID]) {
        let pattern = #"\[ACTION:([A-Za-z0-9_]+)\]"#
        var found: [CodaAIActionID] = []
        var clean = raw
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            for match in matches where match.numberOfRanges >= 2 {
                let token = ns.substring(with: match.range(at: 1))
                if let action = CodaAIActionID(rawValue: token), !found.contains(action) {
                    found.append(action)
                }
            }
            clean = regex.stringByReplacingMatches(in: raw, range: NSRange(location: 0, length: ns.length), withTemplate: "")
        }
        return (clean.trimmingCharacters(in: .whitespacesAndNewlines), found)
    }

    nonisolated static func buildOfflineAnswer(for query: String, noticePrefix: String? = nil) -> CodaAIChatMessage {
        let matches = searchKnowledge(query: query, limit: 2)
        if let best = matches.first {
            var actions = best.actions
            let qLower = query.lowercased()
            if !actions.contains(.openGitHubIssue) && (qLower.contains("bug") || query.contains("建议") || query.contains("加功能")) {
                actions.append(.openGitHubIssue)
                actions.append(.openRepository)
            }
            let body = matches.count > 1
                ? "\(best.answer)\n\n相关推荐：\(matches[1].title) — \(matches[1].answer)"
                : best.answer
            let finalText = noticePrefix.map { "\($0)\n\n\(body)" } ?? body
            return CodaAIChatMessage(
                isUser: false,
                text: finalText,
                isOfflineFallback: true,
                actions: Array(Set(actions)).sorted { $0.rawValue < $1.rawValue }
            )
        }
        let body = "我主要解答本 App 的功能开关、设置位置与故障排查问题。你可以试试问「自动隐藏 0 首空歌单」「灵动岛进度圈」「底栏样式」「Apple Intelligence 端侧」「检查更新」「本地同步」；如需自由对话问答，可切换 Apple 端侧或点右上角 ⚙️ 添加自定义 API 地址。"
        let finalText = noticePrefix.map { "\($0)\n\n\(body)" } ?? body
        return CodaAIChatMessage(
            isUser: false,
            text: finalText,
            isOfflineFallback: true,
            actions: [.openRuntimeMode, .openGitHubIssue, .openRepository]
        )
    }

    // MARK: - Ask Flow (Live Availability Check + Fallback Base URLs + Auto Protocol)

    func clearHistory() {
        messages.removeAll()
    }

    func ask(_ rawQuestion: String) async {
        let question = String(rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CodaAIConfig.maxInputChars))
        guard !question.isEmpty, !isAsking else { return }

        messages.append(CodaAIChatMessage(isUser: true, text: question, isOfflineFallback: false, actions: []))

        let latestAppleAvailability = refreshAppleIntelligenceAvailability()
        let byokState = connectionState
        let plan = Self.resolveExecutionPlan(
            preference: backendPreference,
            appleAvailability: latestAppleAvailability,
            byokState: byokState
        )

        let matches = Self.searchKnowledge(query: question, limit: 3)
        let context = matches.map { "【\($0.title)】\($0.answer) 可用按钮：\($0.actions.map { "[ACTION:\($0.rawValue)]" }.joined(separator: " "))" }
            .joined(separator: "\n")

        switch plan {
        case .offlineOnly(let noticePrefix):
            messages.append(Self.buildOfflineAnswer(for: question, noticePrefix: noticePrefix))

        case .appleIntelligence:
            isAsking = true
            activeStatusText = "正在调用 Apple Intelligence 端侧模型…"
            defer { isAsking = false }
            do {
                let rawAnswer = try await requestAppleIntelligence(question: question, context: context)
                appendParsedAnswer(rawAnswer: rawAnswer, fallbackMatches: matches, prefix: "【Apple 端侧模型】")
            } catch {
                if let conn = byokState.readyConnection {
                    activeStatusText = "端侧调用失败，正在尝试自定义 API…"
                    do {
                        let rawAnswer = try await requestRemoteAI(question: question, context: context, connection: conn)
                        appendParsedAnswer(
                            rawAnswer: rawAnswer,
                            fallbackMatches: matches,
                            prefix: "Apple 端侧调用失败（\(error.localizedDescription)），已改用自定义 API 回答："
                        )
                    } catch let remoteError {
                        messages.append(Self.buildOfflineAnswer(
                            for: question,
                            noticePrefix: "Apple 端侧调用失败（\(error.localizedDescription)），且自定义 API 请求失败（\(remoteError.localizedDescription)），已切换离线知识库秒答："
                        ))
                    }
                } else {
                    messages.append(Self.buildOfflineAnswer(
                        for: question,
                        noticePrefix: "Apple 端侧调用失败（\(error.localizedDescription)），已切换离线知识库秒答："
                    ))
                }
            }

        case .customBYOK(let conn, let fallbackNotice):
            isAsking = true
            activeStatusText = fallbackNotice == nil ? "正在向 \(conn.profileName) 请求回答…" : "端侧暂不可用，正在向自定义 API 请求回答…"
            defer { isAsking = false }
            do {
                let rawAnswer = try await requestRemoteAI(question: question, context: context, connection: conn)
                appendParsedAnswer(rawAnswer: rawAnswer, fallbackMatches: matches, prefix: fallbackNotice)
            } catch {
                let prefix = fallbackNotice.map { "\($0) 自定义接口请求失败（\(error.localizedDescription)），已切换离线知识库秒答：" }
                    ?? "自定义接口请求失败（\(error.localizedDescription)），已为你切换离线知识库秒答："
                messages.append(Self.buildOfflineAnswer(for: question, noticePrefix: prefix))
            }
        }
    }

    private func appendParsedAnswer(rawAnswer: String, fallbackMatches: [CodaAIKnowledgeItem], prefix: String?) {
        let parsed = Self.parseActions(from: rawAnswer)
        var actions = parsed.actions
        if actions.isEmpty, let top = fallbackMatches.first {
            actions = top.actions
        }
        let text = prefix.map { "\($0)\n\n\(parsed.cleanText)" } ?? parsed.cleanText
        messages.append(CodaAIChatMessage(isUser: false, text: text, isOfflineFallback: false, actions: actions))
    }

    private func requestAppleIntelligence(question: String, context: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            #if os(iOS)
            let platformName = "iOS/iPadOS"
            #else
            let platformName = "macOS"
            #endif
            let instructions = Self.systemPrompt + (context.isEmpty ? "" : "\n\n与当前问题最相关的内置知识参考：\n\(context)")
            let session = LanguageModelSession(instructions: instructions)
            let options = GenerationOptions(temperature: 0.2, maximumResponseTokens: CodaAIConfig.maxOutputTokens)
            let prompt = "客户端平台：\(platformName)\n请严格依据上述内置知识参考回答用户问题，避免编造不存在的入口或按钮。\n\n用户问题：\(question)"
            let response = try await session.respond(to: prompt, options: options)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw URLError(.cannotParseResponse) }
            return text
        }
        #endif
        throw URLError(.unsupportedURL)
    }

    /// Tries primary base URL then fallbacks in order; under `.auto`, tries Responses API then Chat Completions.
    private func requestRemoteAI(question: String, context: String, connection: ResolvedAIConnection) async throws -> String {
        #if os(iOS)
        let platformName = "iOS/iPadOS"
        #else
        let platformName = "macOS"
        #endif

        let bases = connection.baseURLs.isEmpty ? [connection.endpointURL] : connection.baseURLs
        let protocols = connection.apiProtocol.attemptSequence
        var lastError: Error = URLError(.badURL)

        for (index, baseURL) in bases.enumerated() {
            if index > 0 {
                activeStatusText = "主地址不可用，正在尝试备用地址 \(index)…"
            }
            var stopAllBases = false
            for proto in protocols {
                guard let req = Self.buildChatRequest(
                    baseURL: baseURL,
                    apiProtocol: proto,
                    apiKey: connection.apiKey,
                    customHeaders: connection.customHeaders,
                    model: connection.model,
                    question: question,
                    context: context,
                    platformName: platformName
                ) else {
                    continue
                }
                do {
                    let (data, response) = try await Self.neutralSession.data(for: req)
                    guard let http = response as? HTTPURLResponse else {
                        lastError = URLError(.badServerResponse)
                        continue
                    }
                    if (200...299).contains(http.statusCode) {
                        if let text = Self.parseResponseText(from: data, apiProtocol: proto) {
                            return text
                        }
                        lastError = URLError(.cannotParseResponse)
                        if connection.apiProtocol == .auto && proto == .responses {
                            continue
                        }
                        break
                    }
                    lastError = NSError(
                        domain: "CodaAIHTTP",
                        code: http.statusCode,
                        userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"]
                    )
                    if connection.apiProtocol == .auto && proto == .responses && Self.shouldFallbackToChatCompletions(statusCode: http.statusCode) {
                        continue
                    }
                    if !Self.shouldTryNextBaseURL(statusCode: http.statusCode) {
                        stopAllBases = true
                    }
                    break
                } catch {
                    lastError = error
                    // On connection/timeout errors, move directly to the next fallback base URL.
                    break
                }
            }
            if stopAllBases { break }
        }
        throw lastError
    }

    // MARK: - External Link Helpers

    static func openGitHubIssuePage() {
        guard let url = URL(string: "https://github.com/\(CodaAIConfig.issueRepository)/issues/new") else { return }
        openExternalURL(url)
    }

    static func openRepositoryPage() {
        guard let url = URL(string: CodaAIConfig.repositoryURL) else { return }
        openExternalURL(url)
    }

    private static func openExternalURL(_ url: URL) {
        #if os(iOS)
        UIApplication.shared.open(url)
        #else
        NSWorkspace.shared.open(url)
        #endif
    }
}
