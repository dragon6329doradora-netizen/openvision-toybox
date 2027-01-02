// OpenVision - MeetingDetailView.swift
// One meeting: summary, decisions, action items (add to Reminders), and the full transcript.

import SwiftUI

struct MeetingDetailView: View {
    let meetingID: UUID

    @ObservedObject private var store = MeetingStore.shared
    @ObservedObject private var controller = MeetingNotesController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var reminderMessage: String?
    @State private var confirmDelete = false

    private var meeting: Meeting? { store.meeting(id: meetingID) }

    var body: some View {
        Group {
            if let meeting {
                content(meeting)
            } else {
                Text("この録音は削除されました。").foregroundColor(.secondary)
            }
        }
        .navigationTitle(meeting?.title ?? "録音")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let meeting {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: MeetingExport.text(meeting), subject: Text(meeting.title)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .confirmationDialog("この録音を削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                store.delete(id: meetingID)
                dismiss()
            }
        } message: {
            Text("音声・文字起こし・要約をこのiPhoneから削除します。")
        }
    }

    private func content(_ m: Meeting) -> some View {
        List {
            Section {
                LabeledContent("日時", value: m.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("長さ", value: MeetingNotesLogic.clock(m.duration))
                if let language = MeetingLanguage.displayName(localeID: m.localeID) {
                    LabeledContent("言葉", value: language)
                }
                if let model = m.summarizedWith {
                    LabeledContent("要約したAI", value: model)
                }
            }

            MeetingAudioSection(meeting: m)

            summarySections(m)

            Section {
                if m.segments.isEmpty {
                    Text("聞き取れた言葉がありませんでした。").foregroundColor(.secondary)
                } else {
                    ForEach(Array(m.segments.enumerated()), id: \.offset) { _, seg in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(MeetingNotesLogic.clock(seg.offset))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                            Text(seg.text).textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text("文字起こし")
            } footer: {
                Text("iPhoneの中で文字にしました。誰が話したかは区別されず、間違いがあることもあります。")
            }

            Section {
                if m.status != .recording {
                    Button {
                        Task { await controller.summarize(id: m.id) }
                    } label: {
                        Label(m.summary == nil ? "要約を作る" : "要約を作り直す", systemImage: "sparkles")
                    }
                    .disabled(controller.summarizingID != nil)
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("録音を削除", systemImage: "trash")
                }
                .disabled(m.status == .recording)
            }
        }
    }

    @ViewBuilder
    private func summarySections(_ m: Meeting) -> some View {
        if controller.summarizingID == m.id || m.status == .summarizing {
            Section {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("要約を作っています…").foregroundColor(.secondary)
                }
            }
        } else if let s = m.summary {
            if !s.overview.isEmpty {
                Section("要約") {
                    Text(s.overview).textSelection(.enabled)
                }
            }
            if !s.decisions.isEmpty {
                Section("決まったこと") {
                    ForEach(Array(s.decisions.enumerated()), id: \.offset) { _, d in
                        Label(d, systemImage: "checkmark.seal").textSelection(.enabled)
                    }
                }
            }
            if !s.actionItems.isEmpty {
                Section {
                    ForEach(s.actionItems) { item in
                        actionRow(item, meetingID: m.id)
                    }
                } header: {
                    Text("やること")
                } footer: {
                    if let reminderMessage { Text(reminderMessage) }
                }
            }
        } else if let error = m.summaryError {
            Section("要約") {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundColor(.orange)
            }
        }
    }

    private func actionRow(_ item: ActionItem, meetingID: UUID) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.task)
                let extras = [item.owner, item.due].compactMap { $0 }
                if !extras.isEmpty {
                    Text(extras.joined(separator: " · ")).font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            if item.addedToReminders {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .accessibilityLabel("リマインダーに追加済み")
            } else {
                Button {
                    Task { reminderMessage = await controller.addToReminders(meetingID: meetingID, itemID: item.id) }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("リマインダーに追加")
            }
        }
    }
}

/// Plain-text version of a meeting for sharing.
enum MeetingExport {
    static func text(_ m: Meeting) -> String {
        var out = ["\(m.title)", "\(m.startedAt.formatted(date: .complete, time: .shortened)) · \(MeetingNotesLogic.clock(m.duration))"]
        if let s = m.summary {
            if !s.overview.isEmpty { out += ["", "要約", s.overview] }
            if !s.decisions.isEmpty { out += ["", "決まったこと"] + s.decisions.map { "• \($0)" } }
            if !s.actionItems.isEmpty { out += ["", "やること"] + s.actionItems.map { "• \($0.spoken)" } }
        }
        out += ["", "文字起こし", m.timestampedTranscript]
        return out.joined(separator: "\n")
    }
}
