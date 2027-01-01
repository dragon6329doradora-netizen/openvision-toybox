// OpenVision - ConversationListView.swift
// List of past conversations with search and delete

import SwiftUI

struct ConversationListView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager

    // The single source of truth. The old version kept a local @State copy that was never
    // even populated — History was permanently empty.
    @ObservedObject private var conversationManager = ConversationManager.shared

    // MARK: - State

    @State private var searchText: String = ""

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                if conversationManager.conversations.isEmpty {
                    emptyState
                } else {
                    conversationList
                }
            }
            .navigationTitle("History")
            .searchable(text: $searchText, prompt: "Search conversations")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        // Fresh conversation: next exchange starts a new History entry with
                        // no carried-over model context.
                        conversationManager.pin(nil)   // asking for a new chat ends the fixed one
                        conversationManager.startNewConversation()
                        ConversationContext.shared.clear()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60))
                .foregroundColor(.secondary)

            Text("No conversations yet")
                .font(.headline)

            Text("Start a conversation with the AI assistant to see your history here.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    // MARK: - Conversation List

    private var conversationList: some View {
        List {
            ForEach(filteredConversations) { conversation in
                NavigationLink {
                    ConversationDetailView(conversation: conversation)
                } label: {
                    ConversationRow(conversation: conversation)
                }
            }
            .onDelete(perform: deleteConversations)
        }
        .listStyle(.plain)
    }

    // MARK: - Filtered Conversations

    private var filteredConversations: [Conversation] {
        conversationManager.search(searchText)
    }

    // MARK: - Methods

    private func deleteConversations(at offsets: IndexSet) {
        // Resolve against the FILTERED list (offsets come from it), then delete via the
        // manager so the removal persists.
        let targets = offsets.map { filteredConversations[$0] }
        for conversation in targets {
            conversationManager.deleteConversation(conversation)
        }
    }
}

// MARK: - Conversation Row

struct ConversationRow: View {
    let conversation: Conversation

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if ConversationManager.shared.pinned?.id == conversation.id {
                    Image(systemName: "pin.fill").font(.caption).foregroundColor(.orange)
                }
                Text(conversation.title)
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                Text(conversation.lastActivityAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let lastMessage = conversation.messages.last {
                Text(lastMessage.content)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            HStack {
                Label("\(conversation.messages.count)", systemImage: "bubble.left")
                    .font(.caption)
                    .foregroundColor(.secondary)

                if conversation.hasPhotos {
                    Label("", systemImage: "photo")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Conversation Detail View

struct ConversationDetailView: View {
    let conversation: Conversation
    @State private var resumed = false
    @ObservedObject private var manager = ConversationManager.shared

    private var isPinned: Bool { manager.pinned?.id == conversation.id }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(conversation.messages) { message in
                    MessageBubble(message: message)
                }
            }
            .padding()
        }
        .navigationTitle(conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Button { manager.pin(isPinned ? nil : conversation) } label: {
                    Label(isPinned ? "固定を外す" : "このチャットに固定", systemImage: isPinned ? "pin.slash" : "pin")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                let unsent = ClaudeHandoff.unsent(conversation)
                Button { ClaudeHandoff.send(unsent, of: conversation) } label: {
                    Label(unsent.isEmpty ? "Claudeに送る（新しい会話なし）" : "Claudeに送る（まだ送っていない分）", systemImage: "paperplane")
                }
                .disabled(unsent.isEmpty)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button { ClaudeHandoff.send(ClaudeHandoff.spoken(conversation), of: conversation) } label: {
                    Label("Claudeに送る（全部）", systemImage: "paperplane.fill")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    // Continue this conversation: make it current (new messages append to it)
                    // and reload its recent exchanges as the model's live context, so the next
                    // "Ok Vision" follow-up picks up where it left off.
                    if !isPinned { manager.pin(nil) }   // otherwise the fixed chat would take over again
                    ConversationManager.shared.resumeConversation(conversation)
                    ConversationContext.shared.seed(from: conversation)
                    resumed = true
                } label: {
                    Label(resumed ? "Resumed" : "Continue", systemImage: resumed ? "checkmark.circle" : "arrow.right.circle")
                }
                .disabled(resumed)
            }
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            // User on the right, assistant on the left — same as the live transcript.
            if message.role == .user {
                Spacer(minLength: 40)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Text(message.content)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(message.role == .user ? AnyShapeStyle(Theme.buttonGradient) : AnyShapeStyle(Color(.systemGray5)))
                    .foregroundColor(message.role == .user ? Color.black.opacity(0.9) : .primary)
                    .cornerRadius(16)

                Text(message.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            if message.role == .assistant {
                Spacer(minLength: 40)
            }
        }
    }
}

#Preview {
    ConversationListView()
        .environmentObject(SettingsManager.shared)
}
