// OpenVision - VoiceSettingsView.swift
// Voice control settings: wake word, conversation timeout

import SwiftUI
import AVFoundation

struct VoiceSettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager


    // MARK: - Computed Properties

    private var selectedVoiceName: String {
        guard let identifier = settingsManager.settings.selectedVoiceIdentifier,
              let voice = AVSpeechSynthesisVoice(identifier: identifier) else {
            return "iPhoneの標準"
        }
        return voice.name
    }

    // MARK: - Body

    /// A "Voice" row that opens a voice list, styled like the Apple Voice row.
    private func voiceRow<Destination: View>(_ title: String, value: String,
                                             @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundColor(.secondary)
            }
        }
    }

    /// Shortcut to the credential a cloud voice uses, with its status.
    private func accountRow<Destination: View>(_ title: String, icon: String, connected: Bool,
                                               @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                Text(connected ? "接続済み" : "設定する")
                    .font(.caption)
                    .foregroundColor(connected ? .green : .orange)
            }
        }
    }

    var body: some View {
        Form {
            // Wake Word Section
            Section {
                Toggle(isOn: $settingsManager.settings.wakeWordEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("声で呼び出す")
                        Text("呼び方を言ったときだけ聞き取ります")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                NavigationLink { WakePhrasesView() } label: {
                    LabeledContent("呼び方", value: settingsManager.settings.activeWakePhrases.map(\.text).joined(separator: "、"))
                }
            } header: {
                Text("呼び出し")
            } footer: {
                if settingsManager.settings.wakeWordEnabled {
                    Text("「\(settingsManager.settings.wakeWord)」と呼ぶと始まります。呼ぶまでは、話した内容をAIに送りません。")
                } else {
                    Text("オフの間は、会話を始めるとずっと聞き取ります。")
                }
            }

            // Microphone Section
            Section {
                Toggle(isOn: $settingsManager.settings.preferGlassesMic) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("メガネのマイクを使う")
                        Text("メガネをかけているときに使います")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("マイク")
            } footer: {
                Text("オンにすると、メガネのマイクで話せます。メガネがつながっていないときは、自動でiPhoneのマイクになります。電池は少し多く使います。")
            }

            // Meeting Notes Section
            Section {
                Toggle("音声ファイルも残す", isOn: $settingsManager.settings.saveMeetingAudio)
                Picker("言葉", selection: $settingsManager.settings.meetingLanguage) {
                    ForEach(MeetingLanguage.options) { Text($0.name).tag($0.id) }
                }
                Picker("マイク", selection: $settingsManager.settings.meetingMicSource) {
                    ForEach(MeetingMicSource.allCases) { Text($0.displayName).tag($0) }
                }
            } header: {
                Text("録音と文字起こし")
            } footer: {
                Text("「OKビジョン、録音を始めて」と言うか、最初の画面の録音ボタンで始まります。\n\n文字起こしはiPhoneの中で行います。要約を作るときは、文字が使っているAI（ChatGPTなど）に送られます。Apple IntelligenceかiPhoneの中のAIなら、外に送りません。HermesとOpenClawを選んでいるときは、Apple Intelligenceが要約します。使っているAIが失敗したときも、Apple Intelligenceで作り直します。")
            }

            // Conversation Section
            Section {
                Picker("話さないと終わるまでの時間", selection: $settingsManager.settings.conversationTimeout) {
                    Text("15秒").tag(TimeInterval(15))
                    Text("30秒").tag(TimeInterval(30))
                    Text("1分").tag(TimeInterval(60))
                    Text("2分").tag(TimeInterval(120))
                    Text("終わらない").tag(TimeInterval(0))
                }
            } header: {
                Text("会話")
            } footer: {
                Text("この時間だまっていると、会話が自動で終わります。")
            }

            // TTS Voice Section
            Section {
                Picker("読み上げの種類", selection: $settingsManager.settings.ttsEngine) {
                    ForEach(TTSEngineType.allCases) { engine in
                        Text(engine.displayName).tag(engine)
                    }
                }

                switch settingsManager.settings.ttsEngine {
                case .appleSystem:
                    Picker("AIの声の大きさ", selection: $settingsManager.settings.voiceBoostDB) {
                        Text("標準").tag(0)
                        Text("少し大きく").tag(6)
                        Text("大きく").tag(10)
                        Text("最大").tag(15)
                    }
                    NavigationLink {
                        VoiceSelectionView()
                    } label: {
                        HStack {
                            Text("Appleの声")
                            Spacer()
                            Text(selectedVoiceName).foregroundColor(.secondary)
                        }
                    }
                case .kokoro:
                    voiceRow("Kokoroの声", value: settingsManager.settings.kokoroVoice) {
                        NeuralVoiceListView(
                            engine: .kokoro,
                            title: "Kokoroの声",
                            selection: $settingsManager.settings.kokoroVoice,
                            voices: KokoroTTSService.voices.map { CloudVoice(id: $0, name: $0, gender: "") },
                            preview: { await KokoroTTSService.shared.speak(NeuralVoiceListView.sampleText, voice: $0) }
                        )
                    }
                    NavigationLink {
                        KokoroSettingsView()
                    } label: {
                        HStack {
                            Label("Kokoroのダウンロード", systemImage: "waveform")
                            Spacer()
                            Text(KokoroTTSService.shared.isModelReady ? "使えます" : "ダウンロード")
                                .font(.caption)
                                .foregroundColor(KokoroTTSService.shared.isModelReady ? .green : .orange)
                        }
                    }
                case .grok:
                    voiceRow("Grokの声", value: settingsManager.settings.grokVoice.capitalized) {
                        NeuralVoiceListView(
                            engine: .grok,
                            title: "Grokの声",
                            selection: $settingsManager.settings.grokVoice,
                            loadVoices: { try await CloudTTSService.fetchGrokVoices() },
                            preview: { await CloudTTSService.grok.speak(NeuralVoiceListView.sampleText, voice: $0) }
                        )
                    }
                    accountRow("Grokのアカウント", icon: "bolt", connected: settingsManager.settings.isGrokConfigured) {
                        GrokSettingsView()
                    }
                case .openAI:
                    voiceRow("OpenAIの声", value: settingsManager.settings.openAITTSVoice.capitalized) {
                        NeuralVoiceListView(
                            engine: .openAI,
                            title: "OpenAIの声",
                            selection: $settingsManager.settings.openAITTSVoice,
                            voices: CloudTTSService.openAIVoices,
                            preview: { await CloudTTSService.openAI.speak(NeuralVoiceListView.sampleText, voice: $0) }
                        )
                    }
                    accountRow("OpenAIのAPIキー", icon: "key", connected: settingsManager.settings.isOpenAIAPIAvailable) {
                        OpenAISettingsView()
                    }
                }
            } header: {
                Text("AIの声")
            } footer: {
                switch settingsManager.settings.ttsEngine {
                case .kokoro:
                    Text("iPhoneの中で動く自然な声です。先に「Kokoroのダウンロード」（約600MB）が必要です。")
                case .grok:
                    Text("Grokの自然な声です。Grokのサインインかキーと、ネット接続が必要です。返事の文字はxAIに送られます。")
                case .openAI:
                    Text("OpenAIの自然な声です。有料のAPIキーが必要で、ChatGPTの契約では使えません。返事の文字はOpenAIに送られます。")
                case .appleSystem:
                    Text("無料で使えるiPhoneの声です。もっと自然にするには、iPhoneの設定 → アクセシビリティ →「読み上げコンテンツ」で、プレミアムか拡張の声を追加してください。")
                }
            }

            // Feedback Section
            Section {
                Toggle(isOn: $settingsManager.settings.playActivationSound) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("合図の音")
                        Text("呼び出せたときに音を鳴らします")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("合図")
            }

            // Info Section
            Section {
                HStack {
                    Text("話しかけ方の例")
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(samplePhrases, id: \.self) { phrase in
                        HStack {
                            Image(systemName: "quote.bubble")
                                .foregroundColor(.secondary)
                            Text(phrase)
                                .font(.subheadline)
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("例")
            } footer: {
                Text("少し言い方が違っても聞き取ります。")
            }
        }
        .navigationTitle("声と読み上げ")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sample Phrases

    private var samplePhrases: [String] {
        let wake = settingsManager.settings.wakeWord
        return [
            "\(wake)、今日の天気は？",
            "\(wake)、写真を撮って",
            "\(wake)、これは何？",
            "\(wake)、録音を始めて"
        ]
    }
}

#Preview {
    NavigationStack {
        VoiceSettingsView()
            .environmentObject(SettingsManager.shared)
    }
}
