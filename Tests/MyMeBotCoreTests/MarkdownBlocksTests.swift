import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Markdown Heading Segmentation")
struct MarkdownHeadingTests {
    @Test("ATX headings parse level and text")
    func headingLevels() {
        #expect(segmentMarkdown("# Title") == [.heading(level: 1, text: "Title")])
        #expect(segmentMarkdown("### Sub") == [.heading(level: 3, text: "Sub")])
        #expect(
            segmentMarkdown("###### Deep") == [.heading(level: 6, text: "Deep")]
        )
    }

    @Test("Seven hashes is not a heading")
    func tooManyHashes() {
        let blocks = segmentMarkdown("####### Nope")
        #expect(blocks == [.paragraph(text: "####### Nope")])
    }

    @Test("Hash without a space is a paragraph")
    func hashNoSpace() {
        #expect(segmentMarkdown("#NoSpace") == [.paragraph(text: "#NoSpace")])
    }
}

@Suite("Markdown Paragraph Segmentation")
struct MarkdownParagraphTests {
    @Test("Plain text becomes a single paragraph")
    func plainTextOneParagraph() {
        let blocks = segmentMarkdown("Just a plain sentence.")
        #expect(blocks == [.paragraph(text: "Just a plain sentence.")])
    }

    @Test("Consecutive lines join into one paragraph")
    func consecutiveLinesJoin() {
        let blocks = segmentMarkdown("Line one\nLine two")
        #expect(blocks == [.paragraph(text: "Line one\nLine two")])
    }

    @Test("Blank line separates paragraphs")
    func blankLineSeparates() {
        let blocks = segmentMarkdown("First\n\nSecond")
        #expect(
            blocks == [.paragraph(text: "First"), .paragraph(text: "Second")]
        )
    }

    @Test("Empty input yields no blocks")
    func emptyInput() {
        #expect(segmentMarkdown("").isEmpty)
        #expect(segmentMarkdown("\n\n  \n").isEmpty)
    }
}

@Suite("Markdown List Segmentation")
struct MarkdownListTests {
    @Test("Bullet list collects items across markers")
    func bulletList() {
        let blocks = segmentMarkdown("- one\n* two\n+ three")
        #expect(blocks == [.bulletList(items: ["one", "two", "three"])])
    }

    @Test("Numbered list collects items")
    func numberedList() {
        let blocks = segmentMarkdown("1. first\n2. second\n3. third")
        #expect(
            blocks == [.numberedList(items: ["first", "second", "third"])]
        )
    }

    @Test("Numbered list accepts paren delimiter")
    func numberedParen() {
        let blocks = segmentMarkdown("1) a\n2) b")
        #expect(blocks == [.numberedList(items: ["a", "b"])])
    }

    @Test("Dash without space is not a bullet")
    func dashNoSpace() {
        let blocks = segmentMarkdown("-nope")
        #expect(blocks == [.paragraph(text: "-nope")])
    }
}

@Suite("Markdown Blockquote Segmentation")
struct MarkdownBlockquoteTests {
    @Test("Single blockquote line")
    func singleQuote() {
        #expect(segmentMarkdown("> quoted") == [.blockquote(text: "quoted")])
    }

    @Test("Multi-line blockquote joins with newlines")
    func multiLineQuote() {
        let blocks = segmentMarkdown("> line a\n> line b")
        #expect(blocks == [.blockquote(text: "line a\nline b")])
    }
}

@Suite("Markdown Code Block Segmentation")
struct MarkdownCodeBlockTests {
    @Test("Fenced code block with language")
    func fencedWithLanguage() {
        let blocks = segmentMarkdown("```swift\nlet x = 1\n```")
        #expect(blocks == [.codeBlock(language: "swift", code: "let x = 1")])
    }

    @Test("Fenced code block without language has nil tag")
    func fencedNoLanguage() {
        let blocks = segmentMarkdown("```\nplain\n```")
        #expect(blocks == [.codeBlock(language: nil, code: "plain")])
    }

    @Test("Multi-line code preserves internal newlines")
    func multiLineCode() {
        let blocks = segmentMarkdown("```\na\nb\nc\n```")
        #expect(blocks == [.codeBlock(language: nil, code: "a\nb\nc")])
    }

    @Test("Unterminated fence extends to EOF without crashing")
    func unterminatedFence() {
        let blocks = segmentMarkdown("```python\nx = 1\ny = 2")
        #expect(
            blocks == [.codeBlock(language: "python", code: "x = 1\ny = 2")]
        )
    }

    @Test("Empty unterminated fence is an empty code block")
    func emptyUnterminatedFence() {
        let blocks = segmentMarkdown("```")
        #expect(blocks == [.codeBlock(language: nil, code: "")])
    }
}

@Suite("Markdown Mixed Document Segmentation")
struct MarkdownMixedTests {
    @Test("Mixed-order document preserves block order")
    func mixedOrder() {
        let doc = """
        # Heading

        A paragraph of text.

        - item one
        - item two

        1. step one
        2. step two

        > a quote

        ```swift
        let y = 2
        ```

        Closing paragraph.
        """
        let blocks = segmentMarkdown(doc)
        #expect(
            blocks == [
                .heading(level: 1, text: "Heading"),
                .paragraph(text: "A paragraph of text."),
                .bulletList(items: ["item one", "item two"]),
                .numberedList(items: ["step one", "step two"]),
                .blockquote(text: "a quote"),
                .codeBlock(language: "swift", code: "let y = 2"),
                .paragraph(text: "Closing paragraph.")
            ]
        )
    }

    @Test("Adjacent blocks without blank lines still split")
    func adjacentBlocks() {
        let blocks = segmentMarkdown("# Title\nparagraph\n- bullet")
        #expect(
            blocks == [
                .heading(level: 1, text: "Title"),
                .paragraph(text: "paragraph"),
                .bulletList(items: ["bullet"])
            ]
        )
    }
}
