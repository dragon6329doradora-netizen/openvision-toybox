// TOYBOX customization - StartConversationIntent.swift
// Starts a conversation or a recording from the iPhone's Action button, Shortcuts or Siri, so there
// is always a hands-on way in even when the glasses' own buttons aren't available to the app.

import AppIntents
import Foundation

@MainActor
final class QuickActions: ObservableObject {
    enum Action { case conversation, recording, photo }
    static let shared = QuickActions()
    /// Waiting to be run by the voice screen. Survives a cold launch until the screen is ready.
    @Published var pending: Action?
    private init() {}
}

struct StartConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "AIと会話（開始・終了）"
    static let description = IntentDescription("AIとの会話を始めます。会話中なら終了します。")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .conversation
        return .result()
    }
}

struct ToggleRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "音声録音（開始・終了）"
    static let description = IntentDescription("音声を文字起こしします。もう一度実行すると終了して要約します。")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .recording
        return .result()
    }
}

struct TakePhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "メガネで写真を撮る"
    static let description = IntentDescription("メガネで写真を1枚撮り、写真アプリに保存します。AIには送りません。")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .photo
        return .result()
    }
}

struct OpenVisionShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartConversationIntent(), phrases: ["\(.applicationName)で会話"],
                    shortTitle: "AIと会話", systemImageName: "waveform")
        AppShortcut(intent: ToggleRecordingIntent(), phrases: ["\(.applicationName)で録音"],
                    shortTitle: "音声録音", systemImageName: "mic")
        AppShortcut(intent: TakePhotoIntent(), phrases: ["\(.applicationName)で写真"],
                    shortTitle: "写真を撮る", systemImageName: "camera")
    }
}
