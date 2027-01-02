// OpenVision - AIBackendProtocol.swift
// The AIBackend contract every conversational backend conforms to, plus shared types.
//
// This is the app's pluggability seam: the voice agent drives whichever backend the user selected
// through this protocol alone — no concrete service types, no downcasts. Adding a backend =
// conform your service + add one case to AIBackendType + one line in AIBackendRegistry.

import Foundation

/// A conversational AI backend the voice agent can drive.
///
/// Capabilities have defaults, so a backend only declares what it actually supports:
/// - `localLLM` — an on-device routing brain (face intents, web search, native tools).
/// - `supportsImageInput` — `sendMessage` accepts a glasses frame for photo commands.
@MainActor
protocol AIBackend: AnyObject {
    /// The settings case this backend serves (drives selection in AIBackendRegistry).
    var backendType: AIBackendType { get }

    /// Full reply, delivered when generation completes.
    var onAgentMessage: ((String) -> Void)? { get set }
    /// Busy-state changes (drives the thinking/listening orb).
    var onProcessingChanged: ((Bool) -> Void)? { get set }

    /// Send a text turn, optionally with an image (only when `supportsImageInput`).
    func sendMessage(_ text: String, imageData: Data?) async throws

    // MARK: Capabilities (defaulted — override only what you support)

    /// On-device routing brain, if this backend has one (Gemma, Apple Intelligence).
    var localLLM: LocalTextLLM? { get }
    /// Whether sendMessage accepts imageData (OpenClaw, OpenAI, Grok, Hermes, Gemma).
    var supportsImageInput: Bool { get }
    /// One-off text generation with no conversation history, document context or tools — used to
    /// summarise meetings. Returns nil when the backend can't do this (Hermes and OpenClaw are
    /// agents with their own sessions), so the caller can fall back to another model.
    func completeText(system: String, prompt: String) async throws -> String?
    /// The context window, in tokens, of an on-device model behind `completeText`, so long input
    /// can be split to fit. nil for cloud models, whose windows are large.
    var textContextTokens: Int? { get }
    /// Whether `completeText` can write in this language (a locale id like "hi_IN"; nil = the
    /// phone's language). Apple Intelligence has no Hindi, for example.
    func canWriteLanguage(_ localeID: String?) -> Bool
}

extension AIBackend {
    var localLLM: LocalTextLLM? { nil }
    var supportsImageInput: Bool { false }
    func completeText(system: String, prompt: String) async throws -> String? { nil }
    var textContextTokens: Int? { nil }
    func canWriteLanguage(_ localeID: String?) -> Bool { true }
}

/// Maps the user's selected `AIBackendType` to the live service instance.
@MainActor
enum AIBackendRegistry {
    static func backend(for type: AIBackendType) -> AIBackend {
        switch type {
        case .openClaw: return OpenClawService.shared
        case .geminiLive: return GeminiLiveService.shared
        case .openAI: return OpenAIService.shared
        case .grok: return GrokService.shared
        case .hermes: return HermesService.shared
        case .appleFoundation: return AppleFoundationService.shared
        case .localGemma: return GemmaLocalService.shared
        }
    }

    /// Every backend, for bulk wiring (e.g. attaching the shared reply/state callbacks once).
    static var all: [AIBackend] { AIBackendType.allCases.map(backend(for:)) }
}

/// Connection state for AI backends
enum AIConnectionState: Equatable, CustomStringConvertible {
    /// Not connected
    case disconnected

    /// Connection attempt in progress
    case connecting

    /// Fully connected and operational
    case connected

    /// Auto-reconnecting after unexpected drop
    case reconnecting(attempt: Int)

    /// App backgrounded, connection intentionally paused
    case suspended

    /// Connection failed after max retries
    case failed(String)

    var isUsable: Bool {
        if case .connected = self { return true }
        return false
    }

    var isAttempting: Bool {
        switch self {
        case .connecting, .reconnecting: return true
        default: return false
        }
    }

    var description: String {
        switch self {
        case .disconnected: return "未接続"
        case .connecting: return "接続中…"
        case .connected: return "接続済み"
        case .reconnecting(let n): return "つなぎ直しています（\(n)回目）…"
        case .suspended: return "一時停止中"
        case .failed(let msg): return "失敗：\(msg)"
        }
    }

    var statusColor: String {
        switch self {
        case .disconnected: return "gray"
        case .connecting, .reconnecting: return "orange"
        case .connected: return "green"
        case .suspended: return "yellow"
        case .failed: return "red"
        }
    }
}

/// Errors specific to AI backends
enum AIBackendError: LocalizedError {
    case notConfigured
    case notConnected
    case connectionFailed
    case connectionTimeout
    case invalidResponse
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "使うAIが設定されていません"
        case .notConnected: return "AIにつながっていません"
        case .connectionFailed: return "AIにつながりませんでした"
        case .connectionTimeout: return "接続に時間がかかりすぎました"
        case .invalidResponse: return "AIの返事を読み取れませんでした"
        case .requestFailed(let msg): return "送れませんでした：\(msg)"
        }
    }
}
