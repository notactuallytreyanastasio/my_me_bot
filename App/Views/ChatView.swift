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
            }
        }
        .padding(.vertical, 12)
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
        HStack {
            if message.role == .user { Spacer(minLength: 60) }

            Text(displayContent)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(backgroundColor, in: bubbleShape)
                .foregroundStyle(foregroundColor)

            if message.role == .assistant { Spacer(minLength: 60) }
        }
        .padding(.horizontal)
    }

    private var displayContent: String {
        var text = message.content
        if text.hasSuffix(" /no_think") {
            text = String(text.dropLast(10))
        }
        return text
    }

    private var backgroundColor: Color {
        message.role == .user ? .blue : Color(.systemGray5)
    }

    private var foregroundColor: Color {
        message.role == .user ? .white : .primary
    }

    private var bubbleShape: some Shape {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }
}
