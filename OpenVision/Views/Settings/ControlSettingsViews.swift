// TOYBOX customization - ControlSettingsViews.swift
// The everyday settings in one place: buttons, names, microphones and the fixed chat.

import SwiftUI

/// "The AI in use", or one that has been set up.
struct AIPicker: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Binding var selection: AIBackendType?

    var body: some View {
        Picker("使うAI", selection: $selection) {
            Text("いま選んでいるAI").tag(AIBackendType?.none)
            ForEach(AIBackendType.allCases.filter { settingsManager.settings.isConfigured($0) || $0 == selection }, id: \.self) {
                Text(settingsManager.settings.isConfigured($0) ? $0.displayName : "\($0.displayName)（未設定）")
                    .tag(AIBackendType?.some($0))
            }
        }
    }
}

struct ButtonSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager

    private func binding(_ button: GlassesButton) -> Binding<ButtonSetting> {
        Binding(get: { settingsManager.settings.buttonSetting(button) },
                set: { settingsManager.settings.buttonSettings[button.rawValue] = $0 })
    }

    var body: some View {
        Form {
            Section {
                Toggle("メガネのボタンで操作", isOn: Binding(
                    get: { settingsManager.settings.glassesButtonsEnabled },
                    set: {
                        settingsManager.settings.glassesButtonsEnabled = $0
                        glassesManager.refreshButtons()
                    }))
                LabeledContent("状態", value: glassesManager.buttonStatus)
            } footer: {
                Text("実験的な機能です。オンの間は、カメラボタンで普通の写真は撮れません。アプリを開いている間だけ使えます。")
            }

            ForEach(GlassesButton.allCases) { button in
                let setting = binding(button)
                Section(button.displayName) {
                    Picker("すること", selection: setting.action) {
                        ForEach(ButtonAction.allCases) { Text($0.displayName).tag($0) }
                    }
                    if setting.wrappedValue.action.usesAI { AIPicker(selection: setting.ai) }
                }
            }

            Section {
                Button("最初の割り当てに戻す") { settingsManager.settings.buttonSettings = [:] }
            } footer: {
                Text("AIを決めたボタンを押すと、そのAIに切り替わり、次に変えるまで続きます。使うAIの一覧には、設定が済んだAIだけが出ます。")
            }
        }
        .navigationTitle("ボタンの割り当て")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WakePhrasesView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @State private var newPhrase = ""

    private var trimmed: String { newPhrase.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                Toggle("声で呼び出す", isOn: $settingsManager.settings.wakeWordEnabled)
            }
            ForEach($settingsManager.settings.wakePhrases) { $phrase in
                Section {
                    Toggle(phrase.text, isOn: $phrase.enabled)
                    if phrase.enabled { AIPicker(selection: $phrase.ai) }
                    Button("削除", role: .destructive) {
                        let id = phrase.id
                        settingsManager.settings.wakePhrases.removeAll { $0.id == id }
                    }
                }
            }
            Section {
                TextField("例：ねえキリちゃん", text: $newPhrase)
                    .autocorrectionDisabled()
                Button("追加") {
                    settingsManager.settings.wakePhrases.append(WakePhrase(text: trimmed))
                    newPhrase = ""
                }
                .disabled(!JapaneseVoice.isUsableWakePhrase(trimmed)
                          || settingsManager.settings.wakePhrases.contains { $0.text == trimmed })
            } header: {
                Text("呼び方を追加")
            } footer: {
                Text("4文字以上で、普段の会話に出てこない言葉にしてください。カタカナかひらがなが聞き取りやすいです。全部オフにすると「OKビジョン」が使われます。\n\nAIを決めた呼び方で呼ぶと、そのAIに切り替わります。会話の途中では切り替わらないので、会話が終わってから呼んでください。")
            }
        }
        .navigationTitle("呼び方")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MicrophoneSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager

    var body: some View {
        Form {
            Section {
                Picker("録音", selection: $settingsManager.settings.meetingMicSource) {
                    ForEach(MeetingMicSource.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("AIとの会話", selection: $settingsManager.settings.preferGlassesMic) {
                    Text("メガネ").tag(true)
                    Text("iPhone").tag(false)
                }
            } footer: {
                Text("iPhone：周りの人の声も広く録れます。机に置いて使います。\nメガネ：自分の声が中心です。音質は電話くらいになります。\n\nメガネがつながっていないときと、メガネのカメラを使っている間は、自動でiPhoneのマイクになります。録音中に変えた場合は、次の録音から変わります。")
            }
            Section { Toggle("録音の音声ファイルも残す", isOn: $settingsManager.settings.saveMeetingAudio) }
        }
        .navigationTitle("マイク")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ChatSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @ObservedObject private var manager = ConversationManager.shared

    private var linkIsValid: Bool {
        let link = settingsManager.settings.claudeChatURL
        return link.isEmpty || ClaudeHandoff.chatURL(link) != nil
    }

    var body: some View {
        Form {
            Section {
                Picker("固定するチャット", selection: Binding(
                    get: { manager.pinned?.id },
                    set: { id in manager.pin(manager.conversations.first { $0.id == id }) })) {
                    Text("固定しない").tag(UUID?.none)
                    ForEach(manager.conversations.filter { !$0.messages.isEmpty || $0.id == manager.pinned?.id }) {
                        Text($0.title).tag(UUID?.some($0.id))
                    }
                }
                Button("新しいチャットを作って固定") {
                    manager.pin(nil)
                    manager.startNewConversation()
                    ConversationContext.shared.clear()
                    if let fresh = manager.currentConversation { manager.pin(fresh) }
                }
            } header: {
                Text("このアプリの中のチャット")
            } footer: {
                Text("固定すると、どのAIとの会話も同じチャットに続けて残ります。AIが覚えているのは直近の数回分です。")
            }

            Section {
                TextField("https://claude.ai/chat/…", text: $settingsManager.settings.claudeChatURL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                if !linkIsValid {
                    Label("claude.ai のチャットのリンクを入れてください", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundColor(.orange)
                }
            } header: {
                Text("送り先のClaudeチャット")
            } footer: {
                Text("History でチャットを開き「Claudeに送る」を押すと、会話の文字をコピーしてこのチャットを開きます。入力欄に貼り付けて送ってください。空欄なら新しいチャットを開きます。自動では送られません。")
            }
        }
        .navigationTitle("チャット")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Carries a conversation over to the official Claude app by copy and paste. An app of our own isn't
/// allowed to write into claude.ai chats, or to use a Claude plan, by itself.
@MainActor
enum ClaudeHandoff {
    private static let sentKey = "claudeHandoff.sentUntil"

    static func chatURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host() == "claude.ai", url.path().hasPrefix("/chat/") else { return nil }
        return url
    }

    /// Messages added since this conversation was last carried over.
    static func unsent(_ conversation: Conversation) -> [Message] {
        let sent = UserDefaults.standard.dictionary(forKey: sentKey)?[conversation.id.uuidString] as? Date ?? .distantPast
        return spoken(conversation).filter { $0.timestamp > sent }
    }

    static func spoken(_ conversation: Conversation) -> [Message] {
        conversation.messages.filter { $0.role == .user || $0.role == .assistant }
    }

    static func text(_ messages: [Message]) -> String {
        messages.map {
            "[\($0.timestamp.formatted(date: .numeric, time: .shortened))] \($0.role == .user ? "私" : "AI")：\($0.content)"
        }.joined(separator: "\n\n")
    }

    static func send(_ messages: [Message], of conversation: Conversation) {
        guard let last = messages.last else { return }
        UIPasteboard.general.string = "メガネで話した内容です。続きの相談に使うので、覚えておいてください。\n\n" + text(messages)
        var sent = UserDefaults.standard.dictionary(forKey: sentKey) ?? [:]
        sent[conversation.id.uuidString] = last.timestamp
        UserDefaults.standard.set(sent, forKey: sentKey)
        let url = chatURL(SettingsManager.shared.settings.claudeChatURL) ?? URL(string: "https://claude.ai/new")!
        UIApplication.shared.open(url)
    }
}
