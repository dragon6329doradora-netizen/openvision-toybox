// OpenVision - AdditionalInstructionsView.swift
// Custom AI instructions editor

import SwiftUI

struct AdditionalInstructionsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    // MARK: - State

    @State private var instructions: String = ""

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            // Editor
            TextEditor(text: $instructions)
                .padding()
                .scrollContentBackground(.hidden)
                .background(Color(.systemGroupedBackground))

            // Character count
            HStack {
                Spacer()
                Text("\(instructions.count)文字")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding()
            }
            .background(Color(.systemGroupedBackground))
        }
        .navigationTitle("AIへのお願い（話し方など）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    saveInstructions()
                    dismiss()
                }
            }

            ToolbarItem(placement: .cancellationAction) {
                Button("キャンセル") {
                    dismiss()
                }
            }
        }
        .onAppear {
            instructions = settingsManager.settings.userPrompt
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Divider()

                Text("ここに書いたことを、AIが毎回守って答えます。例：「短く答えて」「りゅうちゃんと呼んで」")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
            .background(Color(.systemBackground))
        }
    }

    // MARK: - Methods

    private func saveInstructions() {
        settingsManager.settings.userPrompt = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.saveNow()
    }
}

#Preview {
    NavigationStack {
        AdditionalInstructionsView()
            .environmentObject(SettingsManager.shared)
    }
}
