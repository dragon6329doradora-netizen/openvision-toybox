// OpenVision - OpenAISettingsView.swift
// OpenAI (and OpenAI-compatible) backend configuration: API key, or ChatGPT subscription sign-in.

import SwiftUI

struct OpenAISettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    @State private var authMode: OpenAIAuthMode = .apiKey
    @State private var apiKey: String = ""
    @State private var model: String = "gpt-4o-mini"
    @State private var baseURL: String = "https://api.openai.com/v1"

    // ChatGPT subscription
    @State private var subscriptionModel: String = ChatGPTSubscription.defaultModel
    @State private var isSignedIn = OAuthTokenStore.shared.isSignedIn(ChatGPTSubscription.provider)
    @State private var isSigningIn = false
    @State private var subscriptionModels: [ChatGPTSubscription.Model] = []
    @State private var subscriptionError: String?

    var body: some View {
        Form {
            Section {
                Picker("つなぎ方", selection: $authMode) {
                    ForEach(OpenAIAuthMode.allCases) { mode in
                        ConnectMethodRow(title: mode.displayName, summary: mode.summary, icon: mode.icon).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("つなぎ方")
            }

            switch authMode {
            case .apiKey: apiKeySections
            case .chatGPTSubscription: subscriptionSections
            }
        }
        .navigationTitle("OpenAI")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            authMode = settingsManager.settings.openAIAuthMode
            apiKey = settingsManager.settings.openAIAPIKey
            model = settingsManager.settings.openAIModel
            baseURL = settingsManager.settings.openAIBaseURL
            subscriptionModel = settingsManager.settings.openAISubscriptionModel
            isSignedIn = OAuthTokenStore.shared.isSignedIn(ChatGPTSubscription.provider)
        }
        .task(id: isSignedIn) { await loadSubscriptionModels() }
        .onDisappear { saveSettings() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { saveSettings(); dismiss() }
            }
        }
    }

    // MARK: - API key

    @ViewBuilder
    private var apiKeySections: some View {
        // API Key
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("APIキー")
                    .font(.caption)
                    .foregroundColor(.secondary)
                SecureField("sk-…", text: $apiKey)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
            }
        } header: {
            Text("ログイン情報")
        } footer: {
            if apiKey.isEmpty {
                Label("APIキーで使うには必要です", systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange).font(.caption)
            } else {
                Label("APIキーは設定済みです", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green).font(.caption)
            }
        }

        // Model
        Section {
            TextField("モデル（AIの種類）", text: $model)
                .autocapitalization(.none)
                .autocorrectionDisabled()
        } header: {
            Text("モデル（AIの種類）")
        } footer: {
            Text("例：gpt-4o-mini（安くて写真も使えます）、gpt-4o など")
        }

        // Endpoint (for OpenAI-compatible servers)
        Section {
            TextField("接続先のURL", text: $baseURL)
                .autocapitalization(.none)
                .autocorrectionDisabled()
                .keyboardType(.URL)
        } header: {
            Text("接続先")
        } footer: {
            Text("普段は変えなくて大丈夫です。OpenAIと同じ形式の別のサービスを使うときだけ変えます（最後の / は不要）。")
        }

        // Help
        Section {
            Link(destination: URL(string: "https://platform.openai.com/api-keys")!) {
                HStack {
                    Text("APIキーを取るページを開く")
                    Spacer()
                    Image(systemName: "arrow.up.right.square").foregroundColor(.secondary)
                }
            }
        } header: {
            Text("ヘルプ")
        } footer: {
            Text("文字の会話と写真の質問に使えます。APIキーで使うと、使った分の料金がかかります。")
        }
    }

    // MARK: - ChatGPT subscription

    @ViewBuilder
    private var subscriptionSections: some View {
        Section {
            if isSignedIn {
                Label("ChatGPTにサインイン済み", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Button("サインアウト", role: .destructive) {
                    OAuthTokenStore.shared.signOut(ChatGPTSubscription.provider)
                    isSignedIn = false
                    subscriptionModels = []
                }
            } else {
                Button {
                    Task { await signIn() }
                } label: {
                    HStack {
                        Text("ChatGPTでサインイン")
                        Spacer()
                        if isSigningIn { ProgressView() }
                    }
                }
                .disabled(isSigningIn)
            }
        } header: {
            Text("アカウント")
        } footer: {
            if let subscriptionError {
                Label(subscriptionError, systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange).font(.caption)
            } else {
                Text("契約中のChatGPTで使うので、追加の料金はかかりません。公式のAPIではないため、急に使えなくなることがあります。")
            }
        }

        Section {
            if subscriptionModels.isEmpty {
                TextField("モデル（AIの種類）", text: $subscriptionModel)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
            } else {
                Picker("モデル（AIの種類）", selection: $subscriptionModel) {
                    ForEach(modelChoices) { model in
                        Text(model.displayName).tag(model.slug)
                    }
                }
            }
        } header: {
            Text("モデル（AIの種類）")
        } footer: {
            Text("契約中のプランで使えるモデルです。小さいモデルほど返事が早く、会話に向いています。")
        }
    }

    /// The live list, plus the saved model if the server no longer lists it (so the Picker
    /// always has a matching tag).
    private var modelChoices: [ChatGPTSubscription.Model] {
        if subscriptionModels.contains(where: { $0.slug == subscriptionModel }) { return subscriptionModels }
        return [ChatGPTSubscription.Model(slug: subscriptionModel, displayName: subscriptionModel)] + subscriptionModels
    }

    private func signIn() async {
        isSigningIn = true
        subscriptionError = nil
        defer { isSigningIn = false }
        do {
            try await OAuthSignIn.signIn(ChatGPTSubscription.provider)
            isSignedIn = true
        } catch OAuthError.cancelled {
            // User closed the sheet — nothing to report.
        } catch {
            subscriptionError = error.localizedDescription
        }
    }

    private func loadSubscriptionModels() async {
        guard isSignedIn else { return }
        do {
            subscriptionModels = try await ChatGPTSubscription.fetchModels()
            subscriptionError = nil
        } catch is CancellationError {
            // SwiftUI restarted the task (e.g. the sign-in state changed) — not a failure.
        } catch let error as URLError where error.code == .cancelled {
            // Same, surfaced by URLSession.
        } catch {
            subscriptionError = error.localizedDescription
            isSignedIn = OAuthTokenStore.shared.isSignedIn(ChatGPTSubscription.provider)
        }
    }

    private func saveSettings() {
        settingsManager.settings.openAIAuthMode = authMode
        settingsManager.settings.openAIAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.openAIModel = trimmedModel.isEmpty ? "gpt-4o-mini" : trimmedModel
        var url = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if url.hasSuffix("/") { url.removeLast() }
        settingsManager.settings.openAIBaseURL = url.isEmpty ? "https://api.openai.com/v1" : url
        let trimmedSubscriptionModel = subscriptionModel.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.openAISubscriptionModel = trimmedSubscriptionModel.isEmpty
            ? ChatGPTSubscription.defaultModel : trimmedSubscriptionModel
        settingsManager.saveNow()
    }
}

#Preview {
    NavigationStack {
        OpenAISettingsView().environmentObject(SettingsManager.shared)
    }
}
