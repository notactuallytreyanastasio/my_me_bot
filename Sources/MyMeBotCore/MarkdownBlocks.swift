import Foundation

// MARK: - Markdown Block Model (Pure)

/// A single structural block of a Markdown document. Inline spans (bold,
/// italic, inline code, links) are NOT parsed here; they remain in the block's
/// text and are rendered by the view layer. This type is the output of
/// `segmentMarkdown` and is the boundary between the pure core and the shell.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(text: String)
    case bulletList(items: [String])
    case numberedList(items: [String])
    case codeBlock(language: String?, code: String)
    case blockquote(text: String)
}

// MARK: - Segmentation (Pure)

/// Segments raw Markdown `text` into a flat list of `MarkdownBlock`s using
/// line-based parsing. Recognizes ATX headings, fenced code blocks (with
/// unterminated-fence safety), bullet lists, numbered lists, blockquotes, and
/// paragraphs. Never crashes or loops on malformed input.
public func segmentMarkdown(_ text: String) -> [MarkdownBlock] {
    let lines = splitLines(text)
    var blocks: [MarkdownBlock] = []
    var index = 0
    while index < lines.count {
        let line = lines[index]
        if line.trimmingCharacters(in: .whitespaces).isEmpty {
            index += 1
            continue
        }
        let (block, next) = consumeBlock(lines: lines, start: index)
        if let block {
            blocks.append(block)
        }
        index = next
    }
    return blocks
}

/// Splits text into lines on `\n`, normalizing `\r\n` and stripping a single
/// trailing `\r`. Preserves blank lines so paragraph boundaries are detectable.
private func splitLines(_ text: String) -> [String] {
    text
        .replacingOccurrences(of: "\r\n", with: "\n")
        .components(separatedBy: "\n")
        .map { line in
            line.hasSuffix("\r") ? String(line.dropLast()) : line
        }
}

/// Consumes one block starting at `start`. Returns the parsed block (or nil for
/// a line that produces nothing) and the index of the next unconsumed line.
private func consumeBlock(
    lines: [String],
    start: Int
) -> (MarkdownBlock?, Int) {
    let line = lines[start]
    if let fence = fenceLanguage(line) {
        return consumeCodeBlock(lines: lines, start: start, language: fence)
    }
    if let heading = parseHeading(line) {
        return (heading, start + 1)
    }
    if isBlockquote(line) {
        return consumeBlockquote(lines: lines, start: start)
    }
    if bulletMarker(line) != nil {
        return consumeBulletList(lines: lines, start: start)
    }
    if numberedMarker(line) != nil {
        return consumeNumberedList(lines: lines, start: start)
    }
    return consumeParagraph(lines: lines, start: start)
}

// MARK: - Headings

/// Parses an ATX heading (`#`..`######` followed by a space). Returns nil when
/// the line is not a heading or has more than six leading hashes.
private func parseHeading(_ line: String) -> MarkdownBlock? {
    let trimmed = line.drop { $0 == " " }
    var level = 0
    var rest = Substring(trimmed)
    while rest.first == "#" {
        level += 1
        rest = rest.dropFirst()
    }
    guard level >= 1, level <= 6, rest.first == " " else {
        return nil
    }
    let text = rest.drop { $0 == " " }
        .trimmingCharacters(in: .whitespaces)
    return .heading(level: level, text: text)
}

// MARK: - Fenced Code Blocks

/// Returns the (possibly empty) language tag if `line` opens a fenced code
/// block (```), or nil otherwise. An empty tag is normalized to nil by the
/// caller.
private func fenceLanguage(_ line: String) -> String? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix("```") else {
        return nil
    }
    return String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
}

/// Consumes a fenced code block from its opening fence at `start`. Scans for a
/// closing ``` fence; if none exists the block extends to EOF (unterminated
/// fence safety). The language tag is nil when empty.
private func consumeCodeBlock(
    lines: [String],
    start: Int,
    language: String
) -> (MarkdownBlock?, Int) {
    var index = start + 1
    var body: [String] = []
    while index < lines.count {
        if isClosingFence(lines[index]) {
            index += 1
            break
        }
        body.append(lines[index])
        index += 1
    }
    let lang = language.isEmpty ? nil : language
    return (.codeBlock(language: lang, code: body.joined(separator: "\n")), index)
}

/// True when `line` is a closing code fence (``` possibly indented).
private func isClosingFence(_ line: String) -> Bool {
    line.trimmingCharacters(in: .whitespaces) == "```"
}

// MARK: - Blockquotes

/// True when `line` begins a blockquote (`>` after optional spaces).
private func isBlockquote(_ line: String) -> Bool {
    line.drop { $0 == " " }.first == ">"
}

/// Strips a leading `>` and one optional following space from a quote line.
private func stripQuoteMarker(_ line: String) -> String {
    var rest = line.drop { $0 == " " }
    if rest.first == ">" {
        rest = rest.dropFirst()
    }
    if rest.first == " " {
        rest = rest.dropFirst()
    }
    return String(rest)
}

/// Consumes consecutive blockquote lines, joining them with newlines.
private func consumeBlockquote(
    lines: [String],
    start: Int
) -> (MarkdownBlock?, Int) {
    var index = start
    var collected: [String] = []
    while index < lines.count, isBlockquote(lines[index]) {
        collected.append(stripQuoteMarker(lines[index]))
        index += 1
    }
    return (.blockquote(text: collected.joined(separator: "\n")), index)
}

// MARK: - Lists

/// Returns the item text if `line` is a bullet item (`-`, `*`, `+` + space).
private func bulletMarker(_ line: String) -> String? {
    let rest = line.drop { $0 == " " }
    guard let marker = rest.first, "-*+".contains(marker) else {
        return nil
    }
    let afterMarker = rest.dropFirst()
    guard afterMarker.first == " " else {
        return nil
    }
    return afterMarker.drop { $0 == " " }.trimmingCharacters(in: .whitespaces)
}

/// Returns the item text if `line` is a numbered item (`1.` / `2)` + space).
private func numberedMarker(_ line: String) -> String? {
    let rest = line.drop { $0 == " " }
    let digits = rest.prefix { $0.isNumber }
    guard !digits.isEmpty else {
        return nil
    }
    let afterDigits = rest.dropFirst(digits.count)
    guard let delimiter = afterDigits.first, delimiter == "." || delimiter == ")" else {
        return nil
    }
    let afterDelimiter = afterDigits.dropFirst()
    guard afterDelimiter.first == " " else {
        return nil
    }
    return afterDelimiter.drop { $0 == " " }.trimmingCharacters(in: .whitespaces)
}

/// Consumes consecutive bullet-list items into a single `bulletList` block.
private func consumeBulletList(
    lines: [String],
    start: Int
) -> (MarkdownBlock?, Int) {
    var index = start
    var items: [String] = []
    while index < lines.count, let item = bulletMarker(lines[index]) {
        items.append(item)
        index += 1
    }
    return (.bulletList(items: items), index)
}

/// Consumes consecutive numbered-list items into a single `numberedList` block.
private func consumeNumberedList(
    lines: [String],
    start: Int
) -> (MarkdownBlock?, Int) {
    var index = start
    var items: [String] = []
    while index < lines.count, let item = numberedMarker(lines[index]) {
        items.append(item)
        index += 1
    }
    return (.numberedList(items: items), index)
}

// MARK: - Paragraphs

/// True when `line` would start a non-paragraph block, terminating the current
/// paragraph run.
private func startsOtherBlock(_ line: String) -> Bool {
    if line.trimmingCharacters(in: .whitespaces).isEmpty {
        return true
    }
    return fenceLanguage(line) != nil
        || parseHeading(line) != nil
        || isBlockquote(line)
        || bulletMarker(line) != nil
        || numberedMarker(line) != nil
}

/// Consumes consecutive non-blank lines that are not other blocks, joining them
/// into a single paragraph with spaces.
private func consumeParagraph(
    lines: [String],
    start: Int
) -> (MarkdownBlock?, Int) {
    var index = start
    var collected: [String] = []
    while index < lines.count, !startsOtherBlock(lines[index]) {
        collected.append(lines[index].trimmingCharacters(in: .whitespaces))
        index += 1
    }
    let text = collected.joined(separator: "\n")
    return (.paragraph(text: text), index)
}
