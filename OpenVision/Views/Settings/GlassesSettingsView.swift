// OpenVision - GlassesSettingsView.swift
// Meta Ray-Ban glasses registration and status

import SwiftUI
import MWDATCore

struct GlassesSettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var glassesManager: GlassesManager

    // MARK: - State

    @State private var isRegistering: Bool = false
    @State private var errorMessage: String?
    @State private var showingUnregisterConfirmation: Bool = false

    // MARK: - Body

    var body: some View {
        Form {
            // Registration Section
            Section {
                if glassesManager.isRegistered {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("登録済み")
                            .foregroundColor(.green)
                        Spacer()
                        Button("登録を外す") {
                            showingUnregisterConfirmation = true
                        }
                        .foregroundColor(.red)
                        .font(.caption)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Meta AIアプリでメガネを登録すると使えます")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        Button {
                            register()
                        } label: {
                            HStack {
                                Spacer()
                                if isRegistering {
                                    ProgressView()
                                        .padding(.trailing, 8)
                                    Text("Meta AIを開いています…")
                                } else {
                                    Image(systemName: "person.badge.plus")
                                    Text("メガネを登録（Meta AIを開く）")
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isRegistering)
                    }
                }

                if let error = errorMessage {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
            } header: {
                Text("登録")
            } footer: {
                Text("押すとMeta AIアプリが開きます。そこで、このアプリがメガネを使うことを許可してください。")
            }

            // Device Status Section
            if glassesManager.isRegistered {
                Section {
                    HStack {
                        Text("つながっている機器")
                        Spacer()
                        Text("\(glassesManager.connectedDeviceCount)")
                            .foregroundColor(.secondary)
                    }

                    if let device = glassesManager.connectedDevice {
                        HStack {
                            Text("使っている機器")
                            Spacer()
                            Text(device)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack {
                        Text("カメラの映像")
                        Spacer()
                        if glassesManager.isStreaming {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 8, height: 8)
                                Text("使用中")
                                    .foregroundColor(.red)
                            }
                        } else {
                            Text("停止中")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("メガネの状態")
                }

                Section {
                    NavigationLink { ButtonSettingsView() } label: {
                        Label("ボタンの割り当て", systemImage: "button.programmable")
                    }
                }

                // Camera Controls
                Section {
                    Button {
                        Task {
                            await glassesManager.startStreaming()
                        }
                    } label: {
                        Label("カメラを始める", systemImage: "video")
                    }
                    .disabled(glassesManager.isStreaming)

                    // Stages/updates the on-glasses developer component (DWA) via Meta AI.
                    // Sessions die with "Device unavailable"/"Session ended by device" when the
                    // DWA is missing ("DWA did not report its version" in the SDK log) — this is
                    // the SDK's recovery path for that state.
                    Button {
                        Task {
                            do {
                                try await Wearables.shared.openDATGlassesAppUpdate()
                            } catch {
                                glassesManager.errorMessage = "メガネ側アプリの更新画面を開けませんでした：\(error.localizedDescription)"
                            }
                        }
                    } label: {
                        Label("メガネ側アプリの導入・更新", systemImage: "arrow.down.circle")
                    }

                    Button {
                        Task {
                            await glassesManager.stopStreaming()
                        }
                    } label: {
                        Label("カメラを止める", systemImage: "video.slash")
                    }
                    .disabled(!glassesManager.isStreaming)

                    Button {
                        Task {
                            await glassesManager.capturePhoto()
                        }
                    } label: {
                        Label("写真を撮る", systemImage: "camera")
                    }
                    .disabled(!glassesManager.isStreaming)
                } header: {
                    Text("カメラの確認")
                } footer: {
                    Text("メガネとつながっているかを、カメラで確かめられます。")
                }
            }

            // Help Section
            Section {
                Link(destination: URL(string: "https://developer.meta.com/docs/wearables")!) {
                    HStack {
                        Text("Metaの開発者向け説明（英語）")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundColor(.secondary)
                    }
                }

                NavigationLink {
                    TroubleshootingView()
                } label: {
                    Text("困ったとき")
                }
            } header: {
                Text("ヘルプ")
            }
        }
        .navigationTitle("メガネ")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "メガネの登録を外す",
            isPresented: $showingUnregisterConfirmation,
            titleVisibility: .visible
        ) {
            Button("登録を外す", role: .destructive) {
                Task {
                    await glassesManager.unregister()
                }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("このアプリとメガネの接続を外します。また使うには登録し直しが必要です。")
        }
        .alert("エラー", isPresented: .constant(glassesManager.errorMessage != nil)) {
            Button("OK") {
                glassesManager.errorMessage = nil
            }
        } message: {
            if let error = glassesManager.errorMessage {
                Text(error)
            }
        }
    }

    // MARK: - Methods

    private func register() {
        isRegistering = true
        errorMessage = nil

        Task {
            do {
                try await glassesManager.register()
                await MainActor.run {
                    isRegistering = false
                }
            } catch {
                await MainActor.run {
                    isRegistering = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Troubleshooting View

struct TroubleshootingView: View {
    var body: some View {
        List {
            Section("登録できないとき") {
                TroubleshootingItem(
                    title: "Meta AIアプリが開かない",
                    solution: "Meta AIアプリが入っていて、ログインしているか確かめてください。"
                )
                TroubleshootingItem(
                    title: "登録に失敗する",
                    solution: "Meta AIアプリの設定で開発者モードをオンにして、もう一度試してください。"
                )
                TroubleshootingItem(
                    title: "Meta AIにこのアプリが出てこない",
                    solution: "Meta AIアプリの開発者モードがオンか確かめてください。"
                )
            }

            Section("つながらないとき") {
                TroubleshootingItem(
                    title: "メガネが見つからない",
                    solution: "メガネとiPhoneがBluetoothでつながっているか確かめてください。"
                )
                TroubleshootingItem(
                    title: "カメラが始まらない",
                    solution: "メガネのカメラを使っている他のアプリを閉じてください。"
                )
                TroubleshootingItem(
                    title: "映像がきれいに映らない",
                    solution: "明るい場所で、iPhoneをメガネの近くに置いて試してください。"
                )
            }
        }
        .navigationTitle("困ったとき")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TroubleshootingItem: View {
    let title: String
    let solution: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
            Text(solution)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        GlassesSettingsView()
            .environmentObject(GlassesManager.shared)
    }
}
