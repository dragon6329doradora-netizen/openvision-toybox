// TOYBOX customization - ControlSettings.swift
// What each glasses button does, and the names the assistant answers to. Either can bring its own AI.

import Foundation

enum GlassesButton: String, CaseIterable, Identifiable {
    case captureShort, captureDouble, captureHold, temple, action
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .captureShort: return "カメラボタンを短く押す"
        case .captureDouble: return "カメラボタンを2回押す"
        case .captureHold: return "カメラボタンを長押し"
        case .temple: return "テンプルをタップ"
        case .action: return "アクションボタン（ある機種だけ）"
        }
    }

    var defaultSetting: ButtonSetting {
        switch self {
        case .captureShort, .temple, .action: return ButtonSetting(action: .conversation)
        case .captureDouble: return ButtonSetting(action: .photoSave)
        case .captureHold: return ButtonSetting(action: .recording)
        }
    }
}

enum ButtonAction: String, Codable, CaseIterable, Identifiable {
    case conversation, photoSave, photoAsk, recording, silence, newTopic, none
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .conversation: return "AIと会話（開始・終了）"
        case .photoSave: return "写真を撮って保存"
        case .photoAsk: return "写真を撮ってAIに質問"
        case .recording: return "音声録音（開始・終了）"
        case .silence: return "AIの話を止める"
        case .newTopic: return "新しい話題にする"
        case .none: return "何もしない"
        }
    }

    /// Only these start talking to an AI, so only these can choose one.
    var usesAI: Bool { self == .conversation || self == .photoAsk }
}

struct ButtonSetting: Codable, Equatable {
    var action: ButtonAction
    /// nil = the AI in use at the moment.
    var ai: AIBackendType?
}

/// One name to call the assistant by.
struct WakePhrase: Codable, Equatable, Identifiable {
    var id = UUID()
    var text: String
    var enabled = true
    /// nil = the AI in use at the moment.
    var ai: AIBackendType?

    static let defaults = [
        WakePhrase(text: "OKビジョン"),
        WakePhrase(text: "ねえアシスタント", enabled: false),
        WakePhrase(text: "ヘイジャービス", enabled: false),
        WakePhrase(text: "OKトイボックス", enabled: false),
    ]
}
