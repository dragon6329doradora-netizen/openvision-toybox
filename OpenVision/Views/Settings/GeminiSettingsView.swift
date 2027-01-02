// OpenVision - GeminiSettingsView.swift
// Gemini Live API key configuration

import SwiftUI

struct GeminiSettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    // MARK: - State

    @State private var apiKey: String = ""
    @State private var videoFPS: Int = 1

    // MARK: - Body

    var body: some View {
        Form {
            // API Key
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("APIキー")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    SecureField("GeminiのAPIキーを入れる", text: $apiKey)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                }
            } header: {
                Text("ログイン情報")
            } footer: {
                if apiKey.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("Geminiを使うには必要です")
                            .foregroundColor(.orange)
                    }
                    .font(.caption)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("APIキーは設定済みです")
                            .foregroundColor(.green)
                    }
                    .font(.caption)
                }
            }

            // Video Settings
            Section {
                Picker("映像のなめらかさ", selection: $videoFPS) {
                    Text("1秒に1枚（おすすめ）").tag(1)
                    Text("1秒に2枚").tag(2)
                    Text("1秒に5枚").tag(5)
                }
            } header: {
                Text("映像")
            } footer: {
                Text("増やすと、通信量と無料枠を多く使います。普段は1秒に1枚で十分です。")
            }

            // Help
            Section {
                Link(destination: URL(string: "https://aistudio.google.com/app/apikey")!) {
                    HStack {
                        Text("APIキーを取るページを開く")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }

                Link(destination: URL(string: "https://ai.google.dev/gemini-api/docs/live-api")!) {
                    HStack {
                        Text("Gemini Liveの説明（英語）")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("ヘルプ")
            } footer: {
                Text("映像を見せながら、声で会話できるAIです。APIキーには無料の範囲があります。")
            }

            // Info
            Section {
                HStack {
                    Text("マイクの音")
                    Spacer()
                    Text("16kHz PCM")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("AIの音")
                    Spacer()
                    Text("24kHz PCM")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("映像の形式")
                    Spacer()
                    Text("JPEG・1秒に\(videoFPS)枚")
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("技術的な情報")
            }
        }
        .navigationTitle("Gemini Live")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            apiKey = settingsManager.settings.geminiAPIKey
            videoFPS = settingsManager.settings.geminiVideoFPS
        }
        .onDisappear {
            saveSettings()
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    saveSettings()
                    dismiss()
                }
            }
        }
    }

    // MARK: - Methods

    private func saveSettings() {
        settingsManager.settings.geminiAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.geminiVideoFPS = videoFPS
        settingsManager.saveNow()
    }
}

#Preview {
    NavigationStack {
        GeminiSettingsView()
            .environmentObject(SettingsManager.shared)
    }
}
