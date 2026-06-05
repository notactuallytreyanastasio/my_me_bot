import MyMeBotCore
import SwiftUI

struct ChatView: View {
    @Bindable var viewModel: ChatViewModel

    var body: some View {
        VStack(spacing: 0) {
            messageList
            Divider()
            inputBar
        }
        .navigationTitle("Chat")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil, from: nil, for: nil
                    )
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") {
                    viewModel.clearChat()
                }
                .disabled(viewModel.messages.isEmpty)
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                messageContent
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil, from: nil, for: nil
                )
            }
            .onChange(of: viewModel.messages.count) {
                withAnimation {
                    proxy.scrollTo(
                        viewModel.messages.count - 1,
                        anchor: .bottom
                    )
                }
            }
        }
    }

    private var messageContent: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            if viewModel.messages.isEmpty && !viewModel.isGenerating {
                emptyState
            }

            ForEach(
                Array(viewModel.messages.enumerated()),
                id: \.offset
            ) { index, message in
                MessageBubble(message: message)
                    .id(index)
            }

            if viewModel.isGenerating {
                generatingIndicator
            }

            if let error = viewModel.errorMessage {
                errorLabel(error)
                retryButton
            }
        }
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Start a conversation")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var retryButton: some View {
        Button {
            Task {
                await viewModel.retryLast()
            }
        } label: {
            Label("Retry", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
        .padding(.horizontal)
    }

    private var generatingIndicator: some View {
        HStack {
            ProgressView()
                .padding(.horizontal, 4)
            Text("Thinking...")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .id("generating")
    }

    private func errorLabel(_ error: String) -> some View {
        Label(
            error,
            systemImage: "exclamationmark.triangle"
        )
        .foregroundStyle(.red)
        .font(.caption)
        .padding(.horizontal)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField(
                "Message...",
                text: $viewModel.inputText,
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .lineLimit(1 ... 5)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.fill.tertiary, in: .capsule)

            Button {
                Task {
                    await viewModel.sendMessage()
                }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .disabled(
                viewModel.inputText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
                    || viewModel.isGenerating
            )
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

// MARK: - Message Bubble

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        Group {
            if message.role == .user {
                userBubble
            } else {
                assistantBlock
            }
        }
        .padding(.horizontal)
        .contextMenu {
            Button {
                UIPasteboard.general.string = message.content
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
        }
    }

    // ChatGPT-style: assistant replies are full-width padded blocks, not a
    // tight colored bubble, so Markdown (lists, code, headings) can breathe.
    private var assistantBlock: some View {
        MarkdownView(message.content)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // User messages stay as a trailing blue bubble.
    private var userBubble: some View {
        HStack {
            Spacer(minLength: 60)
            Text(message.content)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.blue, in: bubbleShape)
                .foregroundStyle(.white)
                .textSelection(.enabled)
        }
    }

    private var bubbleShape: some Shape {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }
}
