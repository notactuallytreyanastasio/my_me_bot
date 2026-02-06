import MyMeBotCore
import SwiftUI

struct GeneratePostView: View {
    @Bindable var viewModel: PostGenerationViewModel
    @State private var topic = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                topicField
                generateButton
                postPreview
            }
            .padding()
        }
        .navigationTitle("Generate Post")
    }

    private var topicField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Topic (optional)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField(
                "What should the post be about?",
                text: $topic,
                axis: .vertical
            )
            .textFieldStyle(.roundedBorder)
            .lineLimit(1 ... 3)
        }
    }

    private var generateButton: some View {
        Button {
            Task {
                await viewModel.generatePost(
                    topic: topic.isEmpty ? nil : topic
                )
            }
        } label: {
            HStack {
                if viewModel.isGenerating {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(
                        systemName: viewModel.generatedPost == nil
                            ? "wand.and.stars"
                            : "arrow.trianglehead.clockwise"
                    )
                }
                Text(
                    viewModel.isGenerating
                        ? "Generating..."
                        : viewModel.generatedPost == nil
                            ? "Generate Post"
                            : "Regenerate"
                )
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(viewModel.isGenerating)
    }

    @ViewBuilder
    private var postPreview: some View {
        if let post = viewModel.generatedPost {
            postCard(post)
        }

        if let error = viewModel.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .font(.caption)
        }
    }

    private func postCard(
        _ post: ProcessedPost
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(post.text)
                .font(.body)
                .textSelection(.enabled)

            HStack {
                validationBadge(post.validation)
                Spacer()
                Text("\(post.text.count)/\(BlueskyLimits.maxPostLength)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.fill.quaternary, in: .rect(cornerRadius: 12))
    }

    private func validationBadge(
        _ validation: PostValidation
    ) -> some View {
        Group {
            switch validation {
            case .valid:
                Label("Valid", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case let .tooLong(count, limit):
                Label(
                    "\(count)/\(limit) chars",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
            case .empty:
                Label("Empty", systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
            case let .containsProhibitedContent(reason):
                Label(reason, systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
            }
        }
        .font(.caption)
    }
}
