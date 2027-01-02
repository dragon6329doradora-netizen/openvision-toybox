// OpenVision - OpenClawSettingsView.swift
// OpenClaw gateway URL and auth token configuration

import SwiftUI

struct OpenClawSettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    // MARK: - State

    @State private var gatewayURL: String = ""
    @State private var authToken: String = ""
    @State private var isTestingConnection: Bool = false
    @State private var connectionTestResult: ConnectionTestResult?

    enum ConnectionTestResult {
        case success
        case failure(String)
    }

    // MARK: - Body

    var body: some View {
        Form {
            // Connection Settings
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("接続先のURL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("wss://openclaw.example.com", text: $gatewayURL)
                        .textContentType(.URL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("認証トークン")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    SecureField("認証トークンを入れる", text: $authToken)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                }
            } header: {
                Text("接続")
            } footer: {
                Text("OpenClawの接続先URLと認証トークンを入れてください。")
            }

            // Test Connection
            Section {
                Button {
                    testConnection()
                } label: {
                    HStack {
                        Spacer()
                        if isTestingConnection {
                            ProgressView()
                                .padding(.trailing, 8)
                            Text("確認中…")
                        } else {
                            Text("つながるか試す")
                        }
                        Spacer()
                    }
                }
                .disabled(gatewayURL.isEmpty || authToken.isEmpty || isTestingConnection)

                if let result = connectionTestResult {
                    HStack {
                        switch result {
                        case .success:
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("つながりました")
                                .foregroundColor(.green)
                        case .failure(let message):
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.red)
                            Text(message)
                                .foregroundColor(.red)
                                .font(.caption)
                        }
                    }
                }
            }

            // Help
            Section {
                Link(destination: URL(string: "https://github.com/openclaw/openclaw")!) {
                    HStack {
                        Text("OpenClawのページを開く（英語）")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }

                Link(destination: URL(string: "https://openclaw.ai/docs/setup")!) {
                    HStack {
                        Text("準備の説明（英語）")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("ヘルプ")
            } footer: {
                Text("OpenClawは、自分のパソコンなどで動かすAIです。使う人だけ設定してください。")
            }
        }
        .navigationTitle("OpenClaw")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            gatewayURL = settingsManager.settings.openClawGatewayURL
            authToken = settingsManager.settings.openClawAuthToken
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
        settingsManager.settings.openClawGatewayURL = gatewayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.openClawAuthToken = authToken.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.saveNow()
    }

    private func testConnection() {
        // Save settings first so the service has the latest values
        saveSettings()

        isTestingConnection = true
        connectionTestResult = nil

        Task {
            let result = await OpenClawService.shared.testConnection()

            await MainActor.run {
                isTestingConnection = false

                switch result {
                case .success:
                    connectionTestResult = .success
                case .failure(let error):
                    connectionTestResult = .failure(error.localizedDescription)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        OpenClawSettingsView()
            .environmentObject(SettingsManager.shared)
    }
}
