// OpenVision - SettingsView.swift
// Main settings menu with navigation to configuration panels

import SwiftUI

struct SettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                Section("よく使う設定") {
                    NavigationLink { ButtonSettingsView() } label: { Label("ボタンの割り当て", systemImage: "button.programmable") }
                    NavigationLink { WakePhrasesView() } label: { Label("呼び方", systemImage: "person.wave.2") }
                    NavigationLink { MicrophoneSettingsView() } label: { Label("マイク（メガネ・iPhone）", systemImage: "mic") }
                    NavigationLink { ChatSettingsView() } label: { Label("チャットの固定・Claudeに送る", systemImage: "pin") }
                }

                // AI Backend Section
                Section {
                    NavigationLink {
                        AIBackendSettingsView()
                    } label: {
                        HStack {
                            Label("使うAI", systemImage: "cpu")
                            Spacer()
                            Text(settingsManager.settings.aiBackend.displayName)
                                .foregroundColor(.secondary)
                            if !settingsManager.settings.isCurrentBackendConfigured {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(.orange)
                            }
                        }
                    }

                    NavigationLink {
                        WebSearchSettingsView()
                    } label: {
                        HStack {
                            Label("ウェブ検索", systemImage: "magnifyingglass")
                            Spacer()
                            Text(webSearchSummary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    // Only show for Gemini Live (OpenClaw has its own system prompt & memories)
                    if settingsManager.settings.aiBackend == .geminiLive {
                        NavigationLink {
                            AdditionalInstructionsView()
                        } label: {
                            Label("AIへのお願い（話し方など）", systemImage: "text.quote")
                        }

                        NavigationLink {
                            MemoriesView()
                        } label: {
                            HStack {
                                Label("AIに覚えてもらうこと", systemImage: "brain")
                                Spacer()
                                Text("\(settingsManager.settings.memories.count)")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("AI")
                }

                // Hardware Section
                Section {
                    NavigationLink {
                        GlassesSettingsView()
                    } label: {
                        HStack {
                            Label("メガネ", systemImage: "eyeglasses")
                            Spacer()
                            if glassesManager.isRegistered {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                } header: {
                    Text("機器")
                }

                // Voice Section
                Section {
                    NavigationLink {
                        VoiceSettingsView()
                    } label: {
                        HStack {
                            Label("声と読み上げ", systemImage: "mic.fill")
                            Spacer()
                            if settingsManager.settings.wakeWordEnabled {
                                Text(settingsManager.settings.wakeWord)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("オフ")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("会話")
                }

                // Advanced Section
                Section {
                    NavigationLink {
                        DocumentsSettingsView()
                    } label: {
                        Label("資料（説明書など）", systemImage: "books.vertical")
                    }

                    NavigationLink {
                        TelemetrySettingsView()
                    } label: {
                        Label("動作の記録（詳しい人向け）", systemImage: "chart.line.uptrend.xyaxis")
                    }

                    Toggle(isOn: $settingsManager.settings.autoReconnect) {
                        Label("自動でつなぎ直す", systemImage: "arrow.triangle.2.circlepath")
                    }

                    Toggle(isOn: $settingsManager.settings.showTranscripts) {
                        Label("会話の文字を画面に出す", systemImage: "text.bubble")
                    }
                } header: {
                    Text("その他の設定")
                }

                // About Section
                Section {
                    NavigationLink { ReleaseNotesView().navigationTitle("バージョン") } label: {
                        HStack {
                            Label("バージョンと変わった点", systemImage: "info.circle")
                            Spacer()
                            Text("\(Config.appVersion) (\(Config.buildNumber))")
                                .foregroundColor(.secondary)
                        }
                    }

                    Link(destination: URL(string: "https://github.com/rayl15/OpenVision")!) {
                        Label("元になったアプリのページ（英語）", systemImage: "link")
                    }

                    Link(destination: URL(string: "https://github.com/openclaw/openclaw")!) {
                        Label("OpenClawのページを開く（英語）", systemImage: "arrow.up.right.square")
                    }
                } header: {
                    Text("このアプリについて")
                } footer: {
                    Text("MITライセンスで公開されているOpenVisionをもとに作っています。")
                }
            }
            .navigationTitle("設定")
        }
    }

    // MARK: - Helpers

    /// The first source the search cascade tries.
    private var webSearchSummary: String {
        if !settingsManager.settings.tavilyAPIKey.isEmpty { return "Tavily" }
        if settingsManager.settings.keenableSearchEnabled { return "Keenable" }
        return "DuckDuckGo"
    }
}

#Preview {
    SettingsView()
        .environmentObject(SettingsManager.shared)
        .environmentObject(GlassesManager.shared)
}
