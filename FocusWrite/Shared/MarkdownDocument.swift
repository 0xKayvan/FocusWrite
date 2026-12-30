import Foundation

struct MarkdownDocument {
    enum Style: Equatable {
        case heading(Int)
        case bold, italic, boldItalic, strike, highlight, link, code, codeBlock
        case script(superscript: Bool)
        case definitionTerm, definitionBody
        case quote(callout: Callout?, depth: Int)
        case codeFence(isOpening: Bool)
        case delimiter(height: CGFloat)
        case list(indent: CGFloat, quoteDepth: Int = 0)
        case codeToken(MarkdownCode.TokenKind)
    }

    enum Marker {
        case heading(Int), disclosure(Int), bullet, number(String), checkbox(checked: Bool, range: NSRange), footnote(String), rule

        func checkboxEdit(preserving selection: NSRange) -> ShortcutEdit? {
            guard case .checkbox(let checked, let range) = self else { return nil }
            return ShortcutEdit(range: range, replacement: checked ? " " : "x", selection: selection)
        }
    }

    enum Callout: String {
        case note = "Note", tip = "Tip", important = "Important", warning = "Warning", caution = "Caution"

        var symbol: String {
            switch self {
            case .note: "info"
            case .tip: "lightbulb"
            case .important: "circle-exclamation-point"
            case .warning: "triangle-exclamation-point"
            case .caution: "octagon-x"
            }
        }
    }

    struct QuoteBlock {
        let source: NSRange
        let callout: Callout?
        let depth: Int
    }

    struct Fold {
        let id: Int
        let location: Int
        let section: NSRange
        var initiallyCollapsed = false
    }

    struct Heading: Equatable, Identifiable {
        let id: Int
        let level: Int
        let title: String
        let location: Int
        let section: NSRange

        var canFold: Bool { !title.isEmpty && section.length > 0 }
    }

    enum Alignment {
        case leading, center, trailing
    }

    struct TableRow {
        let cells: [String]
        let alignments: [Alignment]
        let weights: [CGFloat]
        let isHeader: Bool
    }

    enum Preview {
        case table(TableRow)
        case image(alt: String, destination: String, block: Bool)
        case math(MarkdownMath.Node, block: Bool)
        case callout(Callout, usesDefaultTitle: Bool)
        case metadata([MarkdownMetadata.Field])
        case mermaid(String)

        var isBlock: Bool {
            switch self {
            case .table, .metadata, .mermaid: true
            case .image(_, _, let block), .math(_, let block): block
            case .callout: false
            }
        }
    }

    struct Element {
        enum Visibility { case always, source, preview }

        let source: NSRange
        var syntax: [NSRange] = []
        var content: NSRange?
        var style: Style?
        var marker: Marker?
        var preview: Preview?
        var destination: String?
        var isNestedListContinuation = false
        var isCompletedTask = false
        var visibility: Visibility = .always
        var revealRange: NSRange?

        func showsSource(at selection: NSRange) -> Bool {
            let range = revealRange ?? source
            if selection.length == 0 {
                return selection.location >= range.location && selection.location <= NSMaxRange(range)
            }
            return NSIntersectionRange(range, selection).length > 0
        }
    }

    struct ReturnEdit {
        let range: NSRange
        let replacement: String
    }

    struct FenceInsertion {
        let text: String
        let caret: NSRange
    }

    struct SourceChange {
        private let replaced: Range<Int>
        private let delta: Int

        init(from oldSource: String, to newSource: String) {
            let old = oldSource as NSString
            let new = newSource as NSString
            var start = 0
            while start < min(old.length, new.length), old.character(at: start) == new.character(at: start) {
                start += 1
            }
            var oldEnd = old.length
            var newEnd = new.length
            while oldEnd > start, newEnd > start, old.character(at: oldEnd - 1) == new.character(at: newEnd - 1) {
                oldEnd -= 1
                newEnd -= 1
            }
            replaced = start..<oldEnd
            delta = newEnd - oldEnd
        }

        func remap(_ location: Int) -> Int? {
            if replaced.contains(location) { return nil }
            return location >= replaced.upperBound ? location + delta : location
        }
    }

    struct ShortcutEdit {
        let range: NSRange
        let replacement: String
        let selection: NSRange
    }

    private struct Line {
        let content: NSRange
        let full: NSRange
    }

    private struct ListItem {
        let column: Int
        let continuation: Int
        let indent: CGFloat
        let isCompletedTask: Bool
    }

    private struct Details {
        let opening: Int
        let summary: Int
        let closing: Int
        let title: NSRange
        let initiallyCollapsed: Bool
    }

    private struct FencedCode {
        let delimiter: String
        let delimiterRange: NSRange
        let language: String
        let opening: Line

        var start: Int { NSMaxRange(opening.full) }

        func closes(with delimiter: String, remainder: String) -> Bool {
            delimiter.first == self.delimiter.first && delimiter.count >= self.delimiter.count &&
                remainder.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    private struct Definitions {
        var links: [String: String] = [:]
        var footnotes: [String: String] = [:]
    }

    private static let heading = try! NSRegularExpression(pattern: #"^[ \t]{0,3}(#{1,6})[ \t]+(.*)$"#)
    private static let closingHashes = try! NSRegularExpression(pattern: #"[ \t]+#+[ \t]*$"#)
    private static let underline = try! NSRegularExpression(pattern: #"^[ \t]{0,3}(=+|-+)[ \t]*$"#)
    private static let fence = try! NSRegularExpression(pattern: #"^[ \t]{0,3}(`{3,}|~{3,})(.*)$"#)
    private static let list = try! NSRegularExpression(pattern: #"^([ \t]*)([-+*]|\d{1,9}[.)])([ \t]+)(?:\[([ xX])\](?:[ \t]+|$))?"#)
    private static let quote = try! NSRegularExpression(pattern: #"^[ \t]{0,3}>[ \t]?"#)
    private static let definition = try! NSRegularExpression(pattern: #"^[ \t]{0,3}:[ \t]+(?=\S)"#)
    private static let detailsOpen = try! NSRegularExpression(pattern: #"^[ \t]{0,3}<details(\s+open(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+))?)?\s*>[ \t]*$"#, options: .caseInsensitive)
    private static let detailsSummary = try! NSRegularExpression(pattern: #"^[ \t]{0,3}<summary>[ \t]*(\S.*?)\s*</summary>[ \t]*$"#, options: .caseInsensitive)
    private static let detailsClose = try! NSRegularExpression(pattern: #"^[ \t]{0,3}</details\s*>[ \t]*$"#, options: .caseInsensitive)
    private static let callout = try! NSRegularExpression(pattern: #"^[ \t]*\[!([A-Za-z]+)\](?:[ \t]+|$)"#)
    private static let rule = try! NSRegularExpression(pattern: #"^[ \t]{0,3}(?:(?:\*[ \t]*){3,}|(?:-[ \t]*){3,}|(?:_[ \t]*){3,})$"#)
    private static let linkDefinition = try! NSRegularExpression(pattern:
        #"^[ \t]{0,3}\[([^\^\[\]][^\[\]]*)\]:[ \t]*(?:<([^<>]+)>|(\S+))(?:[ \t]+(?:"[^"]*"|'[^']*'|\([^)]*\)))?[ \t]*$"#
    )
    private static let footnoteDefinition = try! NSRegularExpression(pattern: #"^[ \t]{0,3}\[\^([^\[\]]+)\]:[ \t]*"#)
    private static let tableDivider = try! NSRegularExpression(pattern: #"^:?-+:?$"#)
    private static let singleLineDisplayMath = try! NSRegularExpression(pattern: #"^[ \t]*\$\$(.+?)\$\$[ \t]*$"#)

    private static let inline = try! NSRegularExpression(pattern: [
        #"\b(?<bare>(?:https?://|www\.)[^\s<>\[\]`]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})"#,
        #"(?<escape>\\[[:punct:]])"#,
        #"(?<!`)(?<code>(?<ticks>`+)(?!`)(?<codeText>.+?)\k<ticks>(?!`))"#,
        #"(?<!\$)\$(?![\s$])(?<mathText>[^$\n]+?)(?<!\s)\$(?![$\d])"#,
        #"<(?<autoLabel>(?:https?://|mailto:)[^\s<>]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})>"#,
        #"(?<image>!)?\[(?<label>(?:\\.|[^\[\]\\])*)\]\([ \t]*(?:<(?<angled>[^<>]*)>|(?<url>(?:\\.|[^\s()\\<>]|\([^()\n]*\))+))(?:[ \t]+(?:"[^"]*"|'[^']*'))?[ \t]*\)"#,
        #"\[\^(?<footnote>[^\[\]]+)\]"#,
        #"(?<referenceImage>!)?\[(?<referenceLabel>[^\[\]]+)\](?:\[(?<referenceID>[^\[\]]*)\])?"#,
        #"(?<triple>\*\*\*|___)(?!\s)(?<boldItalicText>.+?)(?<!\s)\k<triple>"#,
        #"(?<double>\*\*|(?<!\w)__)(?!\s)(?<boldText>.+?)(?<!\s)\k<double>"#,
        #"~~(?!\s)(?<strikeText>.+?)(?<!\s)~~"#,
        #"(?<!=)==(?![=\s])(?<highlightText>.+?)(?<!\s)==(?!=)"#,
        #"\^(?<superscriptText>[^\s^]+)\^"#,
        #"(?<!~)~(?!~)(?<subscriptText>[^\s~]+)~(?!~)"#,
        #"(?<single>\*|(?<!\w)_)(?![\s*_])(?<italicText>.+?)(?<!\s)\k<single>"#
    ].joined(separator: "|"), options: [.caseInsensitive])

    let elements: [Element]
    let quoteBlocks: [QuoteBlock]
    let detailsFolds: [Fold]

    func headings(in source: String) -> [Heading] {
        let text = source as NSString
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var headings: [Heading] = []
        var boundaries: [(level: Int, location: Int)] = []
        for element in elements.reversed() {
            guard case .heading(let level)? = element.marker, let content = element.content else { continue }
            while let next = boundaries.last, next.level > level { boundaries.removeLast() }
            let sectionStart = NSMaxRange(text.lineRange(for: NSRange(location: NSMaxRange(element.source) - 1, length: 0)))
            let sectionEnd = boundaries.last?.location ?? text.length
            var section = NSRange(location: sectionStart, length: sectionEnd - sectionStart)
            if text.rangeOfCharacter(from: .whitespacesAndNewlines.inverted, range: section).location == NSNotFound {
                section.length = 0
            }
            boundaries.append((level, element.source.location))

            let start = element.syntax.first.map(NSMaxRange) ?? content.location
            let end = element.syntax.dropFirst().first?.location ?? NSMaxRange(content)
            let markdown = text.substring(with: NSRange(location: start, length: end - start))
            let plainText = (try? AttributedString(markdown: markdown, options: options))
                .map { String($0.characters) } ?? markdown
            headings.append(Heading(id: element.source.location, level: level,
                                    title: plainText.trimmingCharacters(in: .whitespacesAndNewlines),
                                    location: start, section: section))
        }
        return headings.reversed()
    }

    func fenceInsertion(in source: String, at caret: NSRange) -> FenceInsertion? {
        let text = source as NSString
        guard caret.length == 0, caret.location >= 2, caret.location <= text.length else { return nil }
        var start = 0
        var contentEnd = 0
        var end = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentEnd, for: caret)
        guard contentEnd == caret.location, (2...5).contains(contentEnd - start) else { return nil }
        let line = text.substring(with: NSRange(location: start, length: contentEnd - start))
        guard line.hasSuffix("``") else { return nil }
        let indent = line.dropLast(2)
        guard indent.allSatisfy({ $0 == " " || $0 == "\t" }) else { return nil }
        guard !elements.contains(where: { element in
            guard element.showsSource(at: caret) else { return false }
            if element.style == .codeBlock { return true }
            switch element.preview {
            case .metadata?, .math(_, block: true)?: return true
            default: return false
            }
        }), !hasClosingFence(after: end, in: text) else { return nil }

        let newline: String
        if end > contentEnd {
            newline = text.substring(with: NSRange(location: contentEnd, length: end - contentEnd))
        } else if start > 0 {
            var previousContentEnd = 0
            text.getLineStart(nil, end: nil, contentsEnd: &previousContentEnd, for: NSRange(location: start - 1, length: 0))
            newline = text.substring(with: NSRange(location: previousContentEnd, length: start - previousContentEnd))
        } else {
            newline = "\n"
        }
        let opening = "`" + newline + indent
        return FenceInsertion(text: opening + newline + indent + "```",
                              caret: NSRange(location: caret.location + opening.utf16.count, length: 0))
    }

    private func hasClosingFence(after lineEnd: Int, in text: NSString) -> Bool {
        guard let next = elements.first(where: { $0.style == .codeFence(isOpening: true) && $0.source.location >= lineEnd }),
              let syntax = next.syntax.first, let line = next.content,
              text.character(at: syntax.location) == 96 else { return false }
        let beforeFence = NSRange(location: lineEnd, length: next.source.location - lineEnd)
        return text.substring(with: beforeFence).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            text.substring(with: Self.trailing(syntax, in: line)).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !elements.contains { $0.style == .codeFence(isOpening: false) && $0.source == next.source }
    }

    func shortcutEdit(_ shortcut: WritingShortcut, in source: String, at selection: NSRange) -> ShortcutEdit? {
        let text = source as NSString
        guard selection.location <= text.length, selection.length <= text.length - selection.location,
              !elements.contains(where: { $0.style == .codeBlock && $0.showsSource(at: selection) }) else { return nil }
        if shortcut == .bold || shortcut == .italic {
            return emphasisEdit(shortcut == .bold ? "**" : "*", in: text, at: selection)
        }
        if shortcut == .link {
            let label = selection.length == 0 ? "Link" : text.substring(with: selection)
                .components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "[", with: "\\[")
                .replacingOccurrences(of: "]", with: "\\]")
            return ShortcutEdit(range: selection, replacement: "[\(label)](https://)",
                                selection: NSRange(location: selection.location + label.utf16.count + 3, length: 8))
        }

        var start = 0
        var end = 0
        text.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: selection.location, length: 0))
        let line = NSRange(location: start, length: end - start)
        if case .heading(let level) = shortcut {
            return headingEdit(level, line: line, in: text, selection: selection)
        }
        guard let marker = elements.first(where: { element in
            guard case .list? = element.style else { return false }
            return element.source == line && element.marker != nil
        })?.marker else { return nil }
        switch shortcut {
        case .task:
            return marker.checkboxEdit(preserving: selection)
        case .indent(let deeper):
            guard NSMaxRange(selection) <= end else { return nil }
            let body = Self.quotePrefix(in: source, range: line).map { Self.trailing($0.range, in: line) } ?? line
            guard let item = Self.match(Self.list, in: source, range: body) else { return nil }
            return listIndentEdit(deeper, line: line, body: body, item: item, source: source, selection: selection)
        default: return nil
        }
    }

    private func emphasisEdit(_ delimiter: String, in text: NSString, at selection: NSRange) -> ShortcutEdit? {
        if selection.length == 0 { return emphasisLineEdit(delimiter, in: text, at: selection) }
        var index = selection.location
        let selectionEnd = NSMaxRange(selection)
        var edits: [ShortcutEdit] = []
        while index < selectionEnd {
            var contentEnd = index
            var lineEnd = index
            text.getLineStart(nil, end: &lineEnd, contentsEnd: &contentEnd, for: NSRange(location: index, length: 0))
            let line = text.substring(with: NSRange(location: index, length: max(0, min(contentEnd, selectionEnd) - index)))
            if let first = line.firstIndex(where: { !$0.isWhitespace }),
               let last = line.lastIndex(where: { !$0.isWhitespace }) {
                let range = NSRange(location: index + line[..<first].utf16.count, length: line[first...last].utf16.count)
                edits.append(emphasisLineEdit(delimiter, in: text, at: range))
            }
            index = lineEnd
        }
        guard let first = edits.first, let last = edits.last else { return nil }
        if edits.count == 1 { return first }
        let replacement = NSMutableString(string: "")
        var next = first.range.location
        for edit in edits {
            replacement.append(text.substring(with: NSRange(location: next, length: edit.range.location - next)))
            replacement.append(edit.replacement)
            next = NSMaxRange(edit.range)
        }
        let suffix = last.replacement.utf16.count - (NSMaxRange(last.selection) - last.range.location)
        let range = NSRange(location: first.range.location, length: next - first.range.location)
        let end = range.location + replacement.length - suffix
        return ShortcutEdit(range: range, replacement: replacement as String,
                            selection: NSRange(location: first.selection.location, length: end - first.selection.location))
    }

    private func emphasisLineEdit(_ delimiter: String, in text: NSString, at selection: NSRange) -> ShortcutEdit {
        let start = selection.location
        let style: Style = delimiter == "**" ? .bold : .italic
        if let element = elements.last(where: { element in
            guard element.style == style || element.style == .boldItalic, let content = element.content else { return false }
            let coversContent = start >= element.source.location && start <= content.location &&
                NSMaxRange(selection) >= NSMaxRange(content) && NSMaxRange(selection) <= NSMaxRange(element.source)
            return coversContent ||
                (selection.length == 0 && NSLocationInRange(start, content))
        }), let content = element.content {
            let remaining = element.style == .boldItalic ? (style == .bold ? "*" : "**") : ""
            let replacement = remaining + text.substring(with: content) + remaining
            let selectionStart = element.source.location + remaining.count
            let nextSelection = selection.length == 0
                ? NSRange(location: selectionStart + start - content.location, length: 0)
                : NSRange(location: selectionStart, length: content.length)
            return ShortcutEdit(range: element.source, replacement: replacement, selection: nextSelection)
        }
        return ShortcutEdit(range: selection, replacement: delimiter + text.substring(with: selection) + delimiter,
                            selection: NSRange(location: start + delimiter.count, length: selection.length))
    }

    private func headingEdit(_ level: Int, line: NSRange, in text: NSString, selection: NSRange) -> ShortcutEdit? {
        guard (1...6).contains(level), NSMaxRange(selection) <= NSMaxRange(line) else { return nil }
        let marker = String(repeating: "#", count: level) + " "
        if let heading = elements.first(where: { element in
            if case .heading? = element.style { return element.source.location == line.location }
            return false
        }) {
            if let prefix = heading.syntax.first {
                let indent = text.substring(with: prefix).prefix { $0 == " " || $0 == "\t" }
                return Self.replacingPrefix(prefix, with: String(indent) + marker, at: selection)
            }
            return ShortcutEdit(range: heading.source, replacement: marker + text.substring(with: line),
                                selection: NSRange(location: selection.location + marker.utf16.count, length: selection.length))
        }
        let indent = text.substring(with: line).prefix { $0 == " " }
        guard indent.count <= 3 else { return nil }
        return Self.replacingPrefix(NSRange(location: line.location + indent.utf16.count, length: 0), with: marker, at: selection)
    }

    private static func replacingPrefix(_ range: NSRange, with replacement: String, at selection: NSRange) -> ShortcutEdit {
        let end = range.location + replacement.utf16.count
        let shift = replacement.utf16.count - range.length
        let start = max(end, selection.location + shift)
        let selectionEnd = max(start, NSMaxRange(selection) + shift)
        return ShortcutEdit(range: range, replacement: replacement, selection: NSRange(location: start, length: selectionEnd - start))
    }

    private func listIndentEdit(_ deeper: Bool, line: NSRange, body: NSRange, item: NSTextCheckingResult,
                                source: String, selection: NSRange) -> ShortcutEdit? {
        let text = source as NSString
        let indentRange = item.range(at: 1)
        let indent = text.substring(with: indentRange)
        let column = Self.indentation(in: indent)
        guard deeper || column > 0 else { return nil }
        let delta = deeper ? 2 : -min(2, column)
        let replacementIndent = String(repeating: " ", count: column + delta)
        let prefixEdit = Self.replacingPrefix(indentRange, with: replacementIndent, at: selection)

        let quoteDepth = Self.quotePrefix(in: source, range: line)?.depth ?? 0
        var next = NSMaxRange(text.lineRange(for: line))
        let replacement = NSMutableString(string: replacementIndent + text.substring(with: NSRange(location: NSMaxRange(indentRange), length: next - NSMaxRange(indentRange))))
        var last = next
        while next < text.length {
            var contentEnd = next
            var end = next
            text.getLineStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: next, length: 0))
            let child = NSRange(location: next, length: contentEnd - next)
            let quote = Self.quotePrefix(in: source, range: child)
            guard (quote?.depth ?? 0) == quoteDepth else { break }
            let childBody = quote.map { Self.trailing($0.range, in: child) } ?? child
            let whitespace = String(text.substring(with: childBody).prefix { $0 == " " || $0 == "\t" })
            if whitespace.utf16.count == childBody.length {
                next = end
                continue
            }
            let childColumn = Self.indentation(in: whitespace)
            guard childColumn > column else { break }
            if next > last {
                replacement.append(text.substring(with: NSRange(location: last, length: next - last)))
            }
            if let quote { replacement.append(text.substring(with: quote.range)) }
            replacement.append(String(repeating: " ", count: childColumn + delta))
            let childContent = childBody.location + whitespace.utf16.count
            replacement.append(text.substring(with: NSRange(location: childContent, length: end - childContent)))
            next = end
            last = end
        }
        return ShortcutEdit(range: NSRange(location: body.location, length: last - body.location),
                            replacement: replacement as String, selection: prefixEdit.selection)
    }

    func returnEdit(in source: String, at selection: NSRange) -> ReturnEdit? {
        let text = source as NSString
        guard selection.location <= text.length else { return nil }
        var start = 0
        var end = 0
        text.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: selection.location, length: 0))
        let line = NSRange(location: start, length: end - start)
        guard line.length > 0, selection.location <= end, selection.length <= end - selection.location else { return nil }

        let quote = Self.quotePrefix(in: source, range: line)
        let quoteRange = quote?.range
        let body = quoteRange.map { Self.trailing($0, in: line) } ?? line
        if let element = elements.first(where: { element in
            guard case .list? = element.style else { return false }
            return element.source == line
        }), let syntax = element.syntax.first, selection.location >= NSMaxRange(syntax) {
            let quoteText = quoteRange.map(text.substring(with:)) ?? ""
            if element.isNestedListContinuation {
                return ReturnEdit(range: selection, replacement: "\n" + quoteText + text.substring(with: syntax))
            }
            if let item = Self.match(Self.list, in: source, range: body),
               quoteRange != nil || item.range(at: 1).length > 0 {
                let content = Self.trailing(item.range, in: body)
                if selection.length == 0, text.substring(with: content).trimmingCharacters(in: .whitespaces).isEmpty {
                    return ReturnEdit(range: Self.trailing(item.range(at: 1), in: body), replacement: "")
                }
                let markerRange: NSRange
                let marker: String
                switch element.marker {
                case .checkbox?:
                    markerRange = item.range(at: 4)
                    marker = " "
                case .number?:
                    markerRange = item.range(at: 2)
                    marker = Self.nextOrderedMarker(text.substring(with: markerRange))
                case .bullet?:
                    return ReturnEdit(range: selection, replacement: "\n" + quoteText + text.substring(with: item.range))
                default:
                    return nil
                }
                let prefix = text.substring(with: item.range) as NSString
                let markerInPrefix = NSRange(location: markerRange.location - item.range.location, length: markerRange.length)
                return ReturnEdit(range: selection, replacement: "\n" + quoteText + prefix.replacingCharacters(in: markerInPrefix, with: marker))
            }
        }

        guard let quoteRange,
              let element = elements.first(where: { element in
                  guard case .quote? = element.style else { return false }
                  return element.source == line
              }), let syntax = element.syntax.first, selection.location >= NSMaxRange(syntax) else { return nil }
        let prefix = text.substring(with: quoteRange)
        if selection.length == 0, text.substring(with: body).trimmingCharacters(in: .whitespaces).isEmpty {
            let indent = prefix.prefix { $0 == " " || $0 == "\t" }.utf16.count
            let range = NSRange(location: start + indent, length: line.length - indent)
            return ReturnEdit(range: range, replacement: "")
        }
        return ReturnEdit(range: selection, replacement: "\n" + prefix + (prefix.hasSuffix(">") ? " " : ""))
    }

    private static func nextOrderedMarker(_ marker: String) -> String {
        let digits = marker.dropLast()
        let values = digits.compactMap(\.wholeNumberValue)
        guard values.count == digits.count, let first = values.first, let scalar = digits.unicodeScalars.first,
              let separator = marker.last, let zero = UnicodeScalar(scalar.value - UInt32(first)) else { return marker }
        let number = values.reduce(0) { $0 * 10 + $1 }
        guard number < 999_999_999 else { return marker }

        let next = String(number + 1)
        let padding = String(repeating: String(zero), count: max(0, digits.count - next.count))
        let localized = String.UnicodeScalarView(next.utf8.compactMap { UnicodeScalar(zero.value + UInt32($0 - 48)) })
        return padding + String(localized) + String(separator)
    }

    init(_ source: String) {
        let string = source as NSString
        let lines = Self.lines(in: string)
        let metadata = MarkdownMetadata.read(from: source)
        let firstContentLine = metadata.map { panel in
            lines.firstIndex { $0.content.location >= NSMaxRange(panel.source) } ?? lines.count
        } ?? 0
        let definitions = Self.definitions(in: source, lines: lines.dropFirst(firstContentLine))
        let detailLines = Self.details(in: source, lines: lines, startingAt: firstContentLine)
        var elements: [Element] = []
        var quoteBlocks: [QuoteBlock] = []
        var detailsFolds: [Fold] = []
        var code: FencedCode?
        var listStack: [ListItem] = []
        var index = firstContentLine

        if let metadata, let opening = lines.first {
            let reveal = NSUnionRange(opening.content, lines[firstContentLine - 1].content)
            elements.append(Element(source: reveal, syntax: [opening.content], content: opening.full,
                                    preview: .metadata(metadata.fields)))
            elements.append(contentsOf: lines[1..<firstContentLine].map { Self.delimiter($0, source: reveal, height: 0) })
        }

        while index < lines.count {
            let line = lines[index]
            index += 1
            if let match = Self.match(Self.fence, in: source, range: line.content) {
                let delimiterRange = match.range(at: 1)
                let delimiter = string.substring(with: delimiterRange)
                let remainder = string.substring(with: match.range(at: 2))
                if let open = code {
                    if open.closes(with: delimiter, remainder: remainder) {
                        Self.appendCode(open, closing: (line, delimiterRange), in: source, into: &elements)
                        code = nil
                        continue
                    }
                } else {
                    let language = remainder.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
                    code = FencedCode(delimiter: delimiter, delimiterRange: delimiterRange, language: language, opening: line)
                    listStack.removeAll()
                    continue
                }
            }

            if code != nil {
                continue
            }
            if let details = detailLines[index - 1] {
                Self.appendDetails(details, lineIndex: index - 1, lines: lines, source: source,
                                   definitions: definitions, into: &elements, folds: &detailsFolds)
                listStack.removeAll()
                continue
            }
            guard line.content.length > 0 else { continue }
            let lineText = string.substring(with: line.content)
            let trimmed = lineText.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            if trimmed == "$$" {
                if let closing = lines[index...].firstIndex(where: { string.substring(with: $0.content).trimmingCharacters(in: .whitespaces) == "$$" }) {
                    let contents = NSRange(location: NSMaxRange(line.full), length: lines[closing].content.location - NSMaxRange(line.full))
                    if let math = MarkdownMath.parse(string.substring(with: contents)) {
                        let block = NSUnionRange(line.content, lines[closing].content)
                        elements.append(Element(
                            source: block, syntax: [line.content], content: line.full,
                            preview: .math(math, block: true)
                        ))
                        for hidden in lines[(index)...closing] {
                            elements.append(Self.delimiter(hidden, source: block))
                        }
                    }
                    index = closing + 1
                    listStack.removeAll()
                    continue
                } else {
                    break
                }
            }
            if let match = Self.match(Self.singleLineDisplayMath, in: source, range: line.content) {
                if let math = MarkdownMath.parse(string.substring(with: match.range(at: 1))) {
                    elements.append(Element(
                        source: line.content, syntax: [line.content], content: line.full,
                        preview: .math(math, block: true)
                    ))
                }
                listStack.removeAll()
                continue
            }

            if Self.match(Self.linkDefinition, in: source, range: line.content) != nil {
                elements.append(Self.delimiter(line))
                listStack.removeAll()
                continue
            }

            if let prefix = Self.quotePrefix(in: source, range: line.content) {
                index = Self.appendQuoteBlock(from: index - 1, prefix: prefix, lines: lines, source: source,
                                              definitions: definitions, elements: &elements, blocks: &quoteBlocks)
                listStack.removeAll()
                continue
            }

            let codeIndent = (listStack.last?.continuation ?? 0) + 4
            if index - 1 == firstContentLine || Self.canStartIndentedCode(after: lines[index - 2], source: source),
               let end = Self.appendIndentedCode(from: index - 1, indentation: codeIndent, lines: lines,
                                                source: string, into: &elements) {
                index = end
                continue
            }

            if let table = Self.table(in: string, lines: lines, startingAt: index - 1) {
                elements.append(contentsOf: table.elements)
                index = table.end
                listStack.removeAll()
                continue
            }

            var body = line.content
            if let match = Self.match(Self.footnoteDefinition, in: source, range: line.content) {
                let key = Self.referenceKey(string.substring(with: match.range(at: 1)))
                let label = definitions.footnotes[key] ?? key
                body = Self.trailing(match.range, in: line.content)
                let indent = max(26, CGFloat(label.count) * 7 + 10)
                elements.append(Element(
                    source: line.content, syntax: [match.range], content: line.full,
                    style: .list(indent: indent), marker: .footnote(label)
                ))
                listStack = [ListItem(column: 0, continuation: 4, indent: indent, isCompletedTask: false)]
            } else if let match = Self.match(Self.heading, in: source, range: line.content) {
                let level = match.range(at: 1).length
                body = match.range(at: 2)
                let prefix = NSRange(location: line.content.location, length: body.location - line.content.location)
                var syntax = [prefix]
                if let closing = Self.closingHashes.firstMatch(in: source, range: body) {
                    body.length = closing.range.location - body.location
                    syntax.append(closing.range)
                }
                elements.append(Element(
                    source: line.content, syntax: syntax, content: line.content,
                    style: .heading(level), marker: .heading(level)
                ))
                listStack.removeAll()
            } else if Self.match(Self.rule, in: source, range: line.content) != nil {
                elements.append(Element(source: line.content, syntax: [line.content], marker: .rule))
                listStack.removeAll()
                continue
            } else if let item = Self.appendListItem(line, in: line.content, source: source, stack: &listStack, into: &elements) {
                body = item
            } else if let continuation = Self.appendListContinuation(line, in: line.content, source: string,
                                                                      stack: &listStack, into: &elements) {
                body = continuation
            } else {
                if index < lines.count, let match = Self.match(Self.underline, in: source, range: lines[index].content) {
                    let underline = lines[index]
                    index += 1
                    let level = string.character(at: match.range(at: 1).location) == 61 ? 1 : 2
                    let block = NSUnionRange(line.content, underline.content)
                    elements.append(Element(
                        source: block, content: line.content, style: .heading(level), marker: .heading(level)
                    ))
                    elements.append(Self.delimiter(underline, source: block))
                } else if let end = Self.appendDefinitionList(term: line, descriptionsAt: index, lines: lines,
                                                               source: source, definitions: definitions, into: &elements) {
                    index = end
                    continue
                }
            }

            Self.parseInline(in: source, range: body, line: line, definitions: definitions, into: &elements)
        }
        if let code { Self.appendCode(code, closing: nil, in: source, into: &elements) }
        self.elements = elements
        self.quoteBlocks = quoteBlocks
        self.detailsFolds = detailsFolds
    }

    private static func quotePrefix(in source: String, range: NSRange) -> (range: NSRange, depth: Int)? {
        var remainder = range
        var depth = 0
        while let prefix = match(quote, in: source, range: remainder) {
            depth += 1
            remainder = trailing(prefix.range, in: remainder)
        }
        guard depth > 0 else { return nil }
        return (NSRange(location: range.location, length: remainder.location - range.location), depth)
    }

    private static func appendQuoteBlock(
        from first: Int, prefix firstPrefix: (range: NSRange, depth: Int), lines: [Line], source: String,
        definitions: Definitions, elements: inout [Element], blocks: inout [QuoteBlock]
    ) -> Int {
        let text = source as NSString
        var index = first
        var stack: [(start: NSRange, callout: Callout?)] = []
        var listStack: [ListItem] = []
        func closeQuotes(to depth: Int, before index: Int) {
            while stack.count > depth {
                let level = stack.count
                let open = stack.removeLast()
                blocks.append(QuoteBlock(source: NSUnionRange(open.start, lines[index - 1].content), callout: open.callout, depth: level))
            }
        }

        while index < lines.count {
            let line = lines[index]
            guard let prefix = index == first ? firstPrefix : quotePrefix(in: source, range: line.content) else { break }
            if stack.count != prefix.depth { listStack.removeAll() }
            closeQuotes(to: prefix.depth, before: index)

            let openingBody = trailing(prefix.range, in: line.content)
            let annotation = stack.count < prefix.depth ? match(callout, in: source, range: openingBody) : nil
            let kind = annotation.flatMap { Callout(rawValue: text.substring(with: $0.range(at: 1)).capitalized) }
            while stack.count < prefix.depth {
                stack.append((line.content, stack.count + 1 == prefix.depth ? kind : nil))
            }
            let syntax = if kind != nil, let annotation { NSUnionRange(prefix.range, annotation.range) } else { prefix.range }
            let body = trailing(syntax, in: line.content)
            elements.append(Element(
                source: line.content, syntax: [syntax], content: line.full, style: .quote(callout: kind, depth: prefix.depth),
                preview: kind.map { .callout($0, usesDefaultTitle: body.length == 0) }
            ))
            var content = body
            if kind == nil, !text.substring(with: body).trimmingCharacters(in: .whitespaces).isEmpty {
                content = appendListItem(line, in: body, source: source, stack: &listStack, quoteDepth: prefix.depth, into: &elements) ??
                    appendListContinuation(line, in: body, source: text, stack: &listStack, quoteDepth: prefix.depth, into: &elements) ?? body
            }
            parseInline(in: source, range: content, line: line, definitions: definitions, into: &elements)
            index += 1
        }
        closeQuotes(to: 0, before: index)
        return index
    }

    private static func appendListItem(
        _ line: Line, in range: NSRange, source: String, stack: inout [ListItem], quoteDepth: Int = 0,
        into elements: inout [Element]
    ) -> NSRange? {
        guard let item = match(list, in: source, range: range) else { return nil }
        let text = source as NSString
        let column = indentation(in: text.substring(with: item.range(at: 1)))
        while let last = stack.last, last.column >= column { stack.removeLast() }
        let raw = text.substring(with: item.range(at: 2))
        let task = item.range(at: 4)
        let checked = task.location != NSNotFound && text.substring(with: task).lowercased() == "x"
        let marker: Marker
        var indent: CGFloat = 22
        if task.location != NSNotFound {
            marker = .checkbox(checked: checked, range: task)
        } else if raw.first?.isNumber == true {
            let number = String(raw.dropLast()) + "."
            marker = .number(number)
            indent = max(indent, CGFloat(number.count) * 7 + 7)
        } else {
            marker = .bullet
        }
        if let parent = stack.last { indent += parent.indent }
        let spaces = text.substring(with: item.range(at: 3))
        stack.append(ListItem(column: column, continuation: column + raw.count + indentation(in: spaces), indent: indent,
                              isCompletedTask: checked))
        elements.append(Element(source: line.content, syntax: [item.range], content: line.full,
                                style: .list(indent: indent, quoteDepth: quoteDepth), marker: marker, isCompletedTask: checked))
        return trailing(item.range, in: range)
    }

    private static func appendListContinuation(
        _ line: Line, in range: NSRange, source: NSString, stack: inout [ListItem], quoteDepth: Int = 0,
        into elements: inout [Element]
    ) -> NSRange? {
        guard !stack.isEmpty else { return nil }
        let whitespace = String(source.substring(with: range).prefix { $0 == " " || $0 == "\t" })
        let column = indentation(in: whitespace)
        while let last = stack.last, column < last.continuation { stack.removeLast() }
        guard let item = stack.last else { return nil }
        let prefix = NSRange(location: range.location, length: whitespace.utf16.count)
        elements.append(Element(source: line.content, syntax: [prefix], content: line.full,
                                style: .list(indent: item.indent, quoteDepth: quoteDepth),
                                isNestedListContinuation: item.column > 0 || quoteDepth > 0,
                                isCompletedTask: item.isCompletedTask))
        return trailing(prefix, in: range)
    }

    private static func canStartIndentedCode(after line: Line, source: String) -> Bool {
        (source as NSString).substring(with: line.content).trimmingCharacters(in: .whitespaces).isEmpty ||
            match(heading, in: source, range: line.content) != nil || match(fence, in: source, range: line.content) != nil
    }

    private static func appendIndentedCode(
        from first: Int, indentation: Int, lines: [Line], source: NSString, into elements: inout [Element]
    ) -> Int? {
        var index = first
        var end = first
        var prefixes: [NSRange] = []
        while index < lines.count {
            let line = lines[index]
            let text = source.substring(with: line.content)
            let whitespace = text.prefix { $0 == " " || $0 == "\t" }
            if whitespace.count == text.count {
                if index == first { return nil }
                index += 1
                continue
            }
            var columns = 0
            let prefix = whitespace.prefix { character in
                guard columns < indentation else { return false }
                columns += character == "\t" ? 4 - columns % 4 : 1
                return true
            }
            guard columns >= indentation else { break }
            prefixes.append(NSRange(location: line.content.location, length: prefix.utf16.count))
            index += 1
            end = index
        }
        guard end > first else { return nil }
        let block = NSUnionRange(lines[first].content, lines[end - 1].content)
        let content = NSUnionRange(lines[first].full, lines[end - 1].full)
        elements.append(Element(source: block, syntax: prefixes, content: content, style: .codeBlock))
        return end
    }

    private static func appendDefinitionList(
        term: Line, descriptionsAt start: Int, lines: [Line], source: String, definitions: Definitions,
        into elements: inout [Element]
    ) -> Int? {
        let text = source as NSString
        var index = start
        var body: [(line: Line, prefix: NSRange)] = []
        while index < lines.count {
            var next = index
            while next < lines.count, text.substring(with: lines[next].content).trimmingCharacters(in: .whitespaces).isEmpty { next += 1 }
            guard next < lines.count else { break }
            let line = lines[next]
            if let marker = match(definition, in: source, range: line.content) {
                body.append((line, marker.range))
            } else if !body.isEmpty {
                let whitespace = String(text.substring(with: line.content).prefix { $0 == " " || $0 == "\t" })
                guard indentation(in: whitespace) >= 2 else { break }
                body.append((line, NSRange(location: line.content.location, length: whitespace.utf16.count)))
            } else {
                break
            }
            index = next + 1
        }
        guard let last = body.last else { return nil }
        let range = NSUnionRange(term.content, last.line.content)
        elements.append(Element(source: term.content, content: term.content, style: .definitionTerm))
        parseInline(in: source, range: term.content, line: term, definitions: definitions, into: &elements)
        for (line, prefix) in body {
            elements.append(Element(source: line.content, syntax: [prefix], content: line.full, style: .definitionBody, revealRange: range))
            parseInline(in: source, range: trailing(prefix, in: line.content), line: line, definitions: definitions, into: &elements)
        }
        return index
    }

    private static func delimiter(_ line: Line, source: NSRange? = nil, height: CGFloat = 4) -> Element {
        Element(source: source ?? line.content, syntax: [line.content], content: line.full, style: .delimiter(height: height))
    }

    private static func details(in source: String, lines: [Line], startingAt first: Int) -> [Int: Details] {
        guard source.range(of: "<details", options: .caseInsensitive) != nil else { return [:] }
        let text = source as NSString
        var index = first
        var result: [Int: Details] = [:]
        var stack: [(opening: Int, summary: Int, title: NSRange, initiallyCollapsed: Bool)] = []
        var openFence: FencedCode?
        while index < lines.count {
            let line = lines[index]
            defer { index += 1 }
            if let match = match(fence, in: source, range: line.content) {
                let delimiter = text.substring(with: match.range(at: 1))
                if let open = openFence {
                    if open.closes(with: delimiter, remainder: text.substring(with: match.range(at: 2))) { openFence = nil }
                } else {
                    openFence = FencedCode(delimiter: delimiter, delimiterRange: match.range(at: 1), language: "", opening: line)
                }
                continue
            }
            guard openFence == nil else { continue }
            if let opening = match(detailsOpen, in: source, range: line.content) {
                var summary = index + 1
                while summary < lines.count, text.substring(with: lines[summary].content).trimmingCharacters(in: .whitespaces).isEmpty {
                    summary += 1
                }
                guard summary < lines.count, let label = match(detailsSummary, in: source, range: lines[summary].content) else { continue }
                stack.append((index, summary, label.range(at: 1), opening.range(at: 1).location == NSNotFound))
                index = summary
            } else if match(detailsClose, in: source, range: line.content) != nil, let open = stack.popLast() {
                let details = Details(opening: open.opening, summary: open.summary, closing: index, title: open.title,
                                      initiallyCollapsed: open.initiallyCollapsed)
                for position in open.opening...open.summary { result[position] = details }
                result[index] = details
            }
        }
        return result
    }

    private static func appendDetails(
        _ details: Details, lineIndex: Int, lines: [Line], source: String, definitions: Definitions,
        into elements: inout [Element], folds: inout [Fold]
    ) {
        let line = lines[lineIndex]
        let reveal = NSUnionRange(lines[details.opening].content, lines[details.summary].content)
        guard lineIndex == details.summary else {
            elements.append(delimiter(line, source: lineIndex < details.summary ? reveal : nil, height: 0))
            return
        }

        let bodyStart = NSMaxRange(line.full)
        let body = NSRange(location: bodyStart, length: lines[details.closing].content.location - bodyStart)
        let id = lines[details.opening].content.location
        let prefix = NSRange(location: line.content.location, length: details.title.location - line.content.location)
        let canFold = body.length > 0
        elements.append(Element(source: line.content, syntax: [prefix, trailing(details.title, in: line.content)],
                                content: details.title, style: .definitionTerm, marker: canFold ? .disclosure(id) : nil,
                                revealRange: reveal))
        parseInline(in: source, range: details.title, line: line, definitions: definitions, into: &elements)
        if canFold {
            folds.append(Fold(id: id, location: details.title.location, section: body, initiallyCollapsed: details.initiallyCollapsed))
        }
    }

    private static func lines(in source: NSString) -> [Line] {
        var lines: [Line] = []
        var start = 0
        while start < source.length {
            var end = start
            var contentEnd = start
            source.getLineStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: start, length: 0))
            lines.append(Line(
                content: NSRange(location: start, length: contentEnd - start),
                full: NSRange(location: start, length: end - start)
            ))
            start = end
        }
        return lines
    }

    private static func match(_ expression: NSRegularExpression, in source: String, range: NSRange) -> NSTextCheckingResult? {
        expression.firstMatch(in: source, range: range)
    }

    private static func trailing(_ prefix: NSRange, in range: NSRange) -> NSRange {
        NSRange(location: NSMaxRange(prefix), length: NSMaxRange(range) - NSMaxRange(prefix))
    }

    private static func indentation(in whitespace: String) -> Int {
        whitespace.reduce(0) { $1 == "\t" ? $0 + 4 - $0 % 4 : $0 + 1 }
    }

    private static func referenceKey(_ label: String) -> String {
        label.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    private static func definitions(in source: String, lines: ArraySlice<Line>) -> Definitions {
        let string = source as NSString
        var result = Definitions()
        var openFence: FencedCode?
        var inMath = false

        for line in lines {
            if !inMath, let match = match(fence, in: source, range: line.content) {
                let delimiter = string.substring(with: match.range(at: 1))
                if let fence = openFence {
                    if fence.closes(with: delimiter, remainder: string.substring(with: match.range(at: 2))) {
                        openFence = nil
                    }
                } else {
                    openFence = FencedCode(delimiter: delimiter, delimiterRange: match.range(at: 1), language: "", opening: line)
                }
                continue
            }
            guard openFence == nil else { continue }
            if string.substring(with: line.content).trimmingCharacters(in: .whitespaces) == "$$" {
                inMath.toggle()
                continue
            }
            guard !inMath else { continue }
            if let match = match(linkDefinition, in: source, range: line.content) {
                let key = referenceKey(string.substring(with: match.range(at: 1)))
                let range = match.range(at: 2).location == NSNotFound ? match.range(at: 3) : match.range(at: 2)
                if result.links[key] == nil { result.links[key] = string.substring(with: range) }
            } else if let match = match(footnoteDefinition, in: source, range: line.content) {
                let key = referenceKey(string.substring(with: match.range(at: 1)))
                if result.footnotes[key] == nil { result.footnotes[key] = String(result.footnotes.count + 1) }
            }
        }
        return result
    }

    private static func table(
        in source: NSString, lines: [Line], startingAt start: Int
    ) -> (elements: [Element], end: Int)? {
        guard start + 1 < lines.count,
              let header = tableCells(source.substring(with: lines[start].content)),
              let divider = tableCells(source.substring(with: lines[start + 1].content), separator: true),
              header.count == divider.count, header.count <= 16,
              divider.allSatisfy({ match(tableDivider, in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }) else { return nil }

        let alignments: [Alignment] = divider.map {
            if $0.hasSuffix(":") { return $0.hasPrefix(":") ? .center : .trailing }
            return .leading
        }
        var rows = [(line: lines[start], cells: header)]
        var end = start + 2
        while end < lines.count, let cells = tableCells(source.substring(with: lines[end].content)) {
            var normalized = Array(cells.prefix(header.count))
            normalized += Array(repeating: "", count: header.count - normalized.count)
            rows.append((lines[end], normalized))
            end += 1
        }
        let block = NSUnionRange(lines[start].content, lines[end - 1].content)
        let weights = header.indices.map { column in
            CGFloat(min(36, max(3, rows.map { $0.cells[column].count }.max() ?? 3)))
        }
        let previews = rows.enumerated().map { index, row in
            Element(
                source: block, syntax: [row.line.content], content: row.line.full,
                preview: .table(TableRow(cells: row.cells, alignments: alignments, weights: weights, isHeader: index == 0))
            )
        }
        return (previews + [delimiter(lines[start + 1], source: block, height: 0.75)], end)
    }

    private static func tableCells(_ line: String, separator: Bool = false) -> [String]? {
        // Count only pipes outside escapes and inline code as separators.
        var cells: [String] = []
        var cell = ""
        var escaped = false
        var codeTicks = 0
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            index = line.index(after: index)
            if escaped {
                cell.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
                cell.append(character)
            } else if character == "`" {
                var count = 1
                while index < line.endIndex, line[index] == "`" {
                    count += 1
                    index = line.index(after: index)
                }
                if codeTicks == count { codeTicks = 0 } else if codeTicks == 0 { codeTicks = count }
                cell += String(repeating: "`", count: count)
            } else if character == "|", codeTicks == 0 {
                cells.append(cell.trimmingCharacters(in: .whitespaces))
                cell = ""
            } else {
                cell.append(character)
            }
        }
        guard !cells.isEmpty || separator else { return nil }
        cells.append(cell.trimmingCharacters(in: .whitespaces))
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("|"), !cells.isEmpty { cells.removeFirst() }
        if line.trimmingCharacters(in: .whitespaces).hasSuffix("|"), cells.last == "" { cells.removeLast() }
        return cells.isEmpty ? nil : cells
    }

    private static func appendCode(
        _ code: FencedCode, closing: (line: Line, delimiter: NSRange)?, in source: String, into elements: inout [Element]
    ) {
        let end = closing?.line.content.location ?? source.utf16.count
        let blockEnd = closing.map { NSMaxRange($0.line.content) } ?? end
        let block = NSRange(location: code.opening.content.location, length: blockEnd - code.opening.content.location)
        let range = NSRange(location: code.start, length: end - code.start)
        let isDiagram = code.language.lowercased() == "mermaid" && closing != nil
        let visibility: Element.Visibility = isDiagram ? .source : .always
        elements.append(Element(source: block, syntax: [code.delimiterRange], content: code.opening.full,
                                style: .codeFence(isOpening: true), visibility: visibility))
        elements.append(Element(source: block, content: range, style: .codeBlock, visibility: visibility))
        if let closing {
            elements.append(Element(source: block, syntax: [closing.delimiter], content: closing.line.full,
                                    style: .codeFence(isOpening: false), visibility: visibility))
            if isDiagram {
                let diagram = (source as NSString).substring(with: range)
                elements.append(Element(source: block, syntax: [code.opening.content], content: code.opening.full,
                                        preview: .mermaid(diagram), visibility: .preview))
                for line in lines(in: diagram as NSString) {
                    let shifted = Line(content: NSRange(location: code.start + line.content.location, length: line.content.length),
                                       full: NSRange(location: code.start + line.full.location, length: line.full.length))
                    elements.append(delimiter(shifted, source: block, height: 0))
                }
                elements.append(delimiter(closing.line, source: block, height: 0))
            }
        }
        for token in MarkdownCode.tokens(in: source, range: range, language: code.language) {
            elements.append(Element(source: token.range, content: token.range, style: .codeToken(token.kind)))
        }
    }

    private static func parseInline(
        in source: String, range: NSRange, line: Line, definitions: Definitions,
        depth: Int = 0, into elements: inout [Element]
    ) {
        guard range.length > 0, depth < 8 else { return }
        let string = source as NSString
        let styles: [(String, Style)] = [
            ("codeText", .code), ("boldItalicText", .boldItalic),
            ("boldText", .bold), ("strikeText", .strike), ("italicText", .italic), ("highlightText", .highlight),
            ("superscriptText", .script(superscript: true)), ("subscriptText", .script(superscript: false))
        ]

        for match in inline.matches(in: source, options: [.withTransparentBounds], range: range) {
            func has(_ group: String) -> Bool { match.range(withName: group).location != NSNotFound }
            func value(_ group: String) -> String? {
                has(group) ? string.substring(with: match.range(withName: group)) : nil
            }

            if has("escape") {
                elements.append(Element(source: match.range, syntax: [NSRange(location: match.range.location, length: 1)]))
            } else if let expression = value("mathText") {
                if let math = MarkdownMath.parse(expression) {
                    elements.append(Element(source: match.range, syntax: [match.range], preview: .math(math, block: false)))
                }
            } else if let label = value("label"), let destination = value("angled") ?? value("url") {
                let content = match.range(withName: "label")
                if has("image") {
                    elements.append(image(in: string, line: line, source: match.range, alt: label, destination: destination))
                } else {
                    elements.append(link(source: match.range, content: content, destination: destination))
                    parseInline(in: source, range: content, line: line, definitions: definitions, depth: depth + 1, into: &elements)
                }
            } else if let id = value("footnote") {
                if let label = definitions.footnotes[referenceKey(id)] {
                    elements.append(Element(
                        source: match.range, syntax: [match.range], preview: .math(.superscriptLabel(label), block: false)
                    ))
                }
            } else if let label = value("referenceLabel") {
                let reference = value("referenceID").flatMap { $0.isEmpty ? nil : $0 } ?? label
                let content = match.range(withName: "referenceLabel")
                if let destination = definitions.links[referenceKey(reference)] {
                    if has("referenceImage") {
                        elements.append(image(in: string, line: line, source: match.range, alt: label, destination: destination))
                    } else {
                        elements.append(link(source: match.range, content: content, destination: destination))
                        parseInline(in: source, range: content, line: line, definitions: definitions, depth: depth + 1, into: &elements)
                    }
                } else {
                    parseInline(in: source, range: content, line: line, definitions: definitions, depth: depth + 1, into: &elements)
                }
            } else if let label = value("autoLabel") {
                elements.append(link(source: match.range, content: match.range(withName: "autoLabel"), destination: linkAddress(label)))
            } else if let text = value("bare") {
                let label = trimLink(text)
                let content = NSRange(location: match.range.location, length: label.utf16.count)
                elements.append(link(source: content, content: content, destination: linkAddress(label)))
            } else if let (group, style) = styles.first(where: { has($0.0) }) {
                let content = match.range(withName: group)
                elements.append(Element(source: match.range, syntax: surrounding(content, in: match.range), content: content, style: style))
                if style != .code {
                    parseInline(in: source, range: content, line: line, definitions: definitions, depth: depth + 1, into: &elements)
                }
            }
        }
    }

    private static func surrounding(_ content: NSRange, in source: NSRange) -> [NSRange] {
        [NSRange(location: source.location, length: content.location - source.location), trailing(content, in: source)]
    }

    private static func link(source: NSRange, content: NSRange, destination: String) -> Element {
        Element(source: source, syntax: surrounding(content, in: source), content: content, style: .link, destination: destination)
    }

    private static func image(in text: NSString, line: Line, source: NSRange, alt: String, destination: String) -> Element {
        let block = text.substring(with: line.content).trimmingCharacters(in: .whitespaces) == text.substring(with: source)
        return Element(
            source: source, syntax: [source], content: block ? line.full : nil,
            preview: .image(alt: alt, destination: destination, block: block)
        )
    }

    private static func trimLink(_ text: String) -> String {
        var end = text.endIndex
        let openParentheses = text.filter { $0 == "(" }.count
        var closeParentheses = text.filter { $0 == ")" }.count
        while end > text.startIndex {
            let last = text.index(before: end)
            if text[last] == ")" && closeParentheses > openParentheses {
                closeParentheses -= 1
            } else if !".,;:!?'\"".contains(text[last]) {
                break
            }
            end = last
        }
        return String(text[..<end])
    }

    private static func linkAddress(_ label: String) -> String {
        if label.lowercased().hasPrefix("www.") { return "https://" + label }
        if label.contains("@"), !label.contains("://"), !label.lowercased().hasPrefix("mailto:") { return "mailto:" + label }
        return label
    }
}
