import SwiftData
import SwiftUI

struct PostHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedPost.savedAt, order: .reverse)
    private var posts: [SavedPost]

    var body: some View {
        Group {
            if posts.isEmpty {
                emptyState
            } else {
                postList
            }
        }
        .navigationTitle("Post History")
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No Saved Posts",
            systemImage: "doc.text",
            description: Text(
                "Generated posts will appear here when you save them."
            )
        )
    }

    private var postList: some View {
        List {
            ForEach(posts) { post in
                PostHistoryRow(post: post)
            }
            .onDelete(perform: deletePosts)
        }
        .listStyle(.plain)
    }

    private func deletePosts(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(posts[index])
        }
    }
}

// MARK: - Post History Row

private struct PostHistoryRow: View {
    @Bindable var post: SavedPost

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(post.text)
                .font(.body)
                .lineLimit(4)
                .textSelection(.enabled)

            HStack {
                if let topic = post.topic, !topic.isEmpty {
                    Text(topic)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary, in: .capsule)
                }

                Text(post.generatedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Text("\(post.characterCount) chars")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer()

                ratingButtons
            }
        }
        .padding(.vertical, 4)
    }

    private var ratingButtons: some View {
        HStack(spacing: 12) {
            Button {
                post.rating = post.rating == .good
                    ? .unrated
                    : .good
            } label: {
                Image(
                    systemName: post.rating == .good
                        ? "hand.thumbsup.fill"
                        : "hand.thumbsup"
                )
                .foregroundStyle(
                    post.rating == .good ? .green : .secondary
                )
            }
            .buttonStyle(.plain)

            Button {
                post.rating = post.rating == .notGood
                    ? .unrated
                    : .notGood
            } label: {
                Image(
                    systemName: post.rating == .notGood
                        ? "hand.thumbsdown.fill"
                        : "hand.thumbsdown"
                )
                .foregroundStyle(
                    post.rating == .notGood ? .red : .secondary
                )
            }
            .buttonStyle(.plain)
        }
    }
}
