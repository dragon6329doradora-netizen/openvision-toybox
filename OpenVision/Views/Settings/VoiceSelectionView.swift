// OpenVision - VoiceSelectionView.swift
// Voice picker for TTS output

import SwiftUI
import AVFoundation

struct VoiceSelectionView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager

    // MARK: - State

    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var isTestingVoice: Bool = false
    @State private var testingVoiceId: String? = nil

    // MARK: - Body

    var body: some View {
        List {
            // System Default Option
            Section {
                voiceRow(
                    name: "iPhoneの標準",
                    quality: nil,
                    identifier: nil,
                    isSelected: settingsManager.settings.selectedVoiceIdentifier == nil
                )
            } footer: {
                Text("iPhoneの設定 → アクセシビリティ →「読み上げコンテンツ」の声を使います")
            }

            // Premium Voices
            let premiumVoices = voices.filter { $0.quality == .premium }
            if !premiumVoices.isEmpty {
                Section {
                    ForEach(premiumVoices, id: \.identifier) { voice in
                        voiceRow(
                            name: voice.name,
                            quality: voice.quality,
                            identifier: voice.identifier,
                            isSelected: settingsManager.settings.selectedVoiceIdentifier == voice.identifier
                        )
                    }
                } header: {
                    Text("プレミアム（最も自然）")
                } footer: {
                    Text("いちばん自然に聞こえる声です")
                }
            }

            // Enhanced Voices
            let enhancedVoices = voices.filter { $0.quality == .enhanced }
            if !enhancedVoices.isEmpty {
                Section {
                    ForEach(enhancedVoices, id: \.identifier) { voice in
                        voiceRow(
                            name: voice.name,
                            quality: voice.quality,
                            identifier: voice.identifier,
                            isSelected: settingsManager.settings.selectedVoiceIdentifier == voice.identifier
                        )
                    }
                } header: {
                    Text("拡張")
                } footer: {
                    Text("標準よりきれいな声です")
                }
            }

            // Default Voices
            let defaultVoices = voices.filter { $0.quality == .default }
            if !defaultVoices.isEmpty {
                Section {
                    ForEach(defaultVoices, id: \.identifier) { voice in
                        voiceRow(
                            name: voice.name,
                            quality: voice.quality,
                            identifier: voice.identifier,
                            isSelected: settingsManager.settings.selectedVoiceIdentifier == voice.identifier
                        )
                    }
                } header: {
                    Text("標準の声")
                }
            }

            // Download More Voices
            Section {
                Link(destination: URL(string: "App-prefs:ACCESSIBILITY&path=SPEECH")!) {
                    HStack {
                        Label("声を追加でダウンロード", systemImage: "square.and.arrow.down")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }
            } footer: {
                Text("iPhoneの設定 → アクセシビリティ →「読み上げコンテンツ」→「声」で追加できます")
            }
        }
        .navigationTitle("読み上げの声")
        .onAppear {
            loadVoices()
        }
    }

    // MARK: - Voice Row

    @ViewBuilder
    private func voiceRow(name: String, quality: AVSpeechSynthesisVoiceQuality?, identifier: String?, isSelected: Bool) -> some View {
        Button {
            selectVoice(identifier: identifier)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .foregroundColor(.primary)

                    if let quality = quality {
                        Text(TTSService.qualityDisplayName(quality))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // Test button
                Button {
                    testVoice(identifier: identifier)
                } label: {
                    if testingVoiceId == identifier {
                        ProgressView()
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "play.circle")
                            .foregroundColor(Theme.accent)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isTestingVoice)

                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundColor(Theme.accent)
                        .fontWeight(.semibold)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func loadVoices() {
        voices = TTSService.availableVoices(for: "ja")
    }

    private func selectVoice(identifier: String?) {
        settingsManager.settings.selectedVoiceIdentifier = identifier
    }

    private func testVoice(identifier: String?) {
        isTestingVoice = true
        testingVoiceId = identifier

        let utterance = AVSpeechUtterance(string: "こんにちは。この声でお話しします。")

        if let identifier = identifier,
           let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        }

        let synthesizer = AVSpeechSynthesizer()
        synthesizer.speak(utterance)

        // Reset state after estimated speech duration
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            isTestingVoice = false
            testingVoiceId = nil
        }
    }
}

#Preview {
    NavigationStack {
        VoiceSelectionView()
            .environmentObject(SettingsManager.shared)
    }
}
