// OpenVision - KokoroSettingsView.swift
// Download / manage the on-device Kokoro neural-TTS model.

import SwiftUI

struct KokoroSettingsView: View {
    @ObservedObject private var kokoro = KokoroTTSService.shared
    @State private var isDownloading = false
    @State private var downloadError: String?
    @State private var modelSizeBytes: Int64 = 0

    private var sizeText: String {
        ByteCountFormatter.string(fromByteCount: modelSizeBytes, countStyle: .file)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: kokoro.isModelReady ? "checkmark.seal.fill" : "arrow.down.circle")
                        .foregroundStyle(kokoro.isModelReady ? .green : .orange)
                    Text(kokoro.isModelReady ? "使えます" : "まだダウンロードしていません")
                        .foregroundStyle(kokoro.isModelReady ? .green : .primary)
                }
            } header: {
                Text("状態")
            } footer: {
                Text("iPhoneの中で動く自然な声です。約600MBをダウンロードすると、ネットがなくても使えます。iPhoneの中で動くAIと同時に使うと、メモリが足りなくなることがあります。")
            }

            Section {
                if isDownloading {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: kokoro.downloadProgress)
                        Text("ダウンロード中… \(Int(kokoro.downloadProgress * 100))%")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        download()
                    } label: {
                        Label(kokoro.isModelReady ? "もう一度ダウンロード" : "ダウンロード", systemImage: "arrow.down.circle")
                    }
                }
                if let downloadError {
                    Text(downloadError).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("モデル（AIの種類）")
            } footer: {
                Text("Wi-Fiで、アプリを開いたまま待ってください。それぞれの声は、初めて使うときに自動でダウンロードされます。")
            }

            if modelSizeBytes > 0 && !isDownloading {
                Section {
                    Button(role: .destructive) {
                        kokoro.deleteModel()
                        modelSizeBytes = 0
                    } label: {
                        HStack {
                            Label("Kokoroを削除", systemImage: "trash")
                            Spacer()
                            Text(sizeText).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("ダウンロードした声を消して容量を空けます。あとで入れ直せます。")
                }
            }
        }
        .navigationTitle("Kokoroの声")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { modelSizeBytes = KokoroTTSService.downloadedSizeBytes() }
    }

    private func download() {
        downloadError = nil
        isDownloading = true
        Task {
            do {
                try await kokoro.downloadModel { _ in }
                modelSizeBytes = KokoroTTSService.downloadedSizeBytes()
            } catch {
                downloadError = error.localizedDescription
            }
            isDownloading = false
        }
    }
}

#Preview {
    NavigationStack { KokoroSettingsView() }
}
