import MyMeBotCore
import SwiftUI

// MARK: - Markdown View

/// Renders Markdown by segmenting it (via the pure-core `segmentMarkdown`) into
/// blocks and laying out each block with native SwiftUI. Inline spans (bold,
/// italic, inline code, links) are rendered through `AttributedString(markdown:)`
/// with a plain-text fallback on parse failure. Selectable and dark-mode safe.
struct MarkdownView: View {
    private let blocks: [MarkdownBlock]

    init(_ text: String) {
        blocks = segmentMarkdown(text)
    }

    init(blocks: [MarkdownBlock]) {
        self.blocks = blocks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case let .heading(level, text):
            inlineText(text)
                .font(headingFont(level))
                .fontWeight(.bold)
        case let .paragraph(text):
            inlineText(text)
        case let .bulletList(items):
            listView(items: items, markers: items.map { _ in "•" })
        case let .numberedList(items):
            listView(
                items: items,
                markers: items.indices.map { "\($0 + 1)." }
            )
        case let .codeBlock(language, code):
            CodeBlockView(language: language, code: code)
        case let .blockquote(text):
            blockquoteView(text)
        }
    }

    // MARK: Lists

    private func listView(items: [String], markers: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(markers[index])
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    inlineText(item)
                }
            }
        }
    }

    // MARK: Blockquote

    private func blockquoteView(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(.secondary)
                .frame(width: 3)
            inlineText(text)
                .foregroundStyle(.secondary)
                .italic()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Inline Rendering

    /// Renders inline Markdown (bold/italic/inline-code/links) as a `Text`,
    /// falling back to plain text if the inline parse throws.
    private func inlineText(_ text: String) -> Text {
        guard let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) else {
            return Text(text)
        }
        return Text(attributed)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title
        case 2: .title2
        default: .title3
        }
    }
}

// MARK: - Code Block View

/// A fenced code block: monospaced text on a secondary background inside a
/// horizontal scroll view, with a copy-to-clipboard button.
private struct CodeBlockView: View {
    let language: String?
    let code: String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
            }
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var header: some View {
        HStack {
            if let language, !language.isEmpty {
                Text(language)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            copyButton
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = code
            copied = true
        } label: {
            Label(
                copied ? "Copied" : "Copy",
                systemImage: copied ? "checkmark" : "doc.on.doc"
            )
            .font(.caption2)
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}
