// OpenVision - AppleIntelligenceSettingsView.swift
// Status screen for the on-device Apple Foundation Models backend. No key or download —
// just shows whether Apple Intelligence is available on this device.

import SwiftUI

struct AppleIntelligenceSettingsView: View {
    @ObservedObject private var apple = AppleFoundationService.shared
    @State private var status: String?   // nil = available

    var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: status == nil ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(status == nil ? .green : .orange)
                    Text(status == nil ? "使えます" : "使えません")
                        .foregroundStyle(status == nil ? .green : .orange)
                }
                if let status {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("状態")
            } footer: {
                Text("iPhoneの中で動くAppleのAIです。無料で、ネットがなくても動きます。iOS 26以降で、Apple Intelligenceに対応したiPhoneが必要です。")
            }

            Section {
                Label("内容はiPhoneの外に出ません", systemImage: "lock.fill")
                Label("大きなダウンロードはいりません", systemImage: "internaldrive")
                Label("文字だけです。写真の質問は他のAIを使います", systemImage: "text.bubble")
            } header: {
                Text("このアプリについて")
            } footer: {
                Text("顔の記憶とウェブ検索も、声で使えます。")
            }
        }
        .navigationTitle("Apple Intelligence")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { status = apple.availabilityMessage }
    }
}

#Preview {
    NavigationStack { AppleIntelligenceSettingsView() }
}
