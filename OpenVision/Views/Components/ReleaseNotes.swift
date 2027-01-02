// TOYBOX customization - ReleaseNotes.swift
// What changed in each version. Shown once after an update, and any time from Settings → バージョン.
// The IPA build stops unless the newest entry matches the version being built.

import SwiftUI

struct ReleaseNote: Identifiable {
    let version: String
    let date: String
    let changes: [String]
    var id: String { version }

    static let all = [
        ReleaseNote(version: "2.17.0", date: "2027-01-02", changes: [
            "画面とお知らせを日本語にしました",
        ]),
        ReleaseNote(version: "2.16.0", date: "2027-01-02", changes: [
            "メガネのボタンごとに、することと使うAIを選べます",
            "呼び方をいくつも登録でき、呼び方ごとに使うAIを決められます",
            "録音とAIとの会話で、メガネとiPhoneのマイクを別々に選べます",
            "チャットを1つに固定できます",
            "会話をコピーして、指定したClaudeのチャットを開けます",
            "画面にバージョンを表示し、更新後に変わった点を知らせます",
        ]),
        ReleaseNote(version: "2.15.0", date: "2027-01-01", changes: [
            "最初のTOYBOX版：日本語の呼び出しと操作、写真だけの撮影、音声ファイルも残す録音、大きめのAIの声",
        ]),
    ]
}

struct ReleaseNotesView: View {
    var body: some View {
        List(ReleaseNote.all) { note in
            Section("\(note.version)（\(note.date)）") {
                ForEach(note.changes, id: \.self) { Text($0) }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shows the notes the first time a new version is opened.
struct ReleaseNotesOnUpdate: ViewModifier {
    @AppStorage("releaseNotes.seenVersion") private var seen = ""
    @State private var isShowing = false

    func body(content: Content) -> some View {
        content
            .onAppear { if seen != Config.appVersion { isShowing = true } }
            .sheet(isPresented: $isShowing, onDismiss: { seen = Config.appVersion }) {
                NavigationStack {
                    ReleaseNotesView()
                        .navigationTitle("バージョン \(Config.appVersion) になりました")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("閉じる") { isShowing = false } }
                        }
                }
            }
    }
}
