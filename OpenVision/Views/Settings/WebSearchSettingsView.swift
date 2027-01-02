// OpenVision - WebSearchSettingsView.swift
// Configure the web-search provider. Tavily (free tier) returns real live content for the
// assistant to summarize; Keenable is an optional source (off by default) that works without
// a key; DuckDuckGo is the keyless fallback.

import SwiftUI

struct WebSearchSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @State private var apiKey: String = ""
    @State private var keenableEnabled = false
    @State private var keenableKey: String = ""

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TavilyのAPIキー")
                        .font(.caption).foregroundColor(.secondary)
                    SecureField("tvly-…", text: $apiKey)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                }
            } header: {
                Text("Tavily（おすすめ）")
            } footer: {
                if apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
                    Label(keenableEnabled
                          ? "キーなし：Keenableで調べ、見つからなければDuckDuckGoを使います。"
                          : "キーなし：DuckDuckGoで調べます。最新のニュースや値段は苦手です。",
                          systemImage: "info.circle")
                        .font(.caption).foregroundColor(.secondary)
                } else {
                    Label("Tavilyは設定済みです。最新の情報を調べられます。", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundColor(.green)
                }
            }

            Section {
                Toggle("Keenableで調べる", isOn: $keenableEnabled)
                if keenableEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("KeenableのAPIキー（なくても可）")
                            .font(.caption).foregroundColor(.secondary)
                        SecureField("空のままでも使えます", text: $keenableKey)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                    }
                }
            } header: {
                Text("Keenable（使わなくても可）")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("オンにすると、調べる言葉がKeenable（keenable.ai）に送られ、記録されます。")
                    Link("Keenableのデータの扱い（英語）", destination: URL(string: "https://docs.keenable.ai/data-privacy")!)
                }
                .font(.caption)
            }

            Section {
                Link(destination: URL(string: "https://app.tavily.com")!) {
                    HStack {
                        Text("Tavilyの無料キーを取るページ")
                        Spacer()
                        Image(systemName: "arrow.up.right.square").foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("ヘルプ")
            } footer: {
                Text("Tavilyは、AI向けの検索サービスです。設定すると、ニュースや値段など最新のことに答えやすくなります。無料の範囲があります。")
            }
        }
        .navigationTitle("ウェブ検索")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            apiKey = settingsManager.settings.tavilyAPIKey
            keenableEnabled = settingsManager.settings.keenableSearchEnabled
            keenableKey = settingsManager.settings.keenableAPIKey
        }
        .onDisappear { save() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
            }
        }
    }

    private func save() {
        settingsManager.settings.tavilyAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.keenableSearchEnabled = keenableEnabled
        settingsManager.settings.keenableAPIKey = keenableKey.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.saveNow()
    }
}

#Preview {
    NavigationStack {
        WebSearchSettingsView().environmentObject(SettingsManager.shared)
    }
}
