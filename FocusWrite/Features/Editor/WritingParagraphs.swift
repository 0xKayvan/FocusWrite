#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct WritingParagraphs {
    struct Format {
        var direction: NSWritingDirection = .leftToRight
        var usesPersianFont = false
        var isCode = false

        var isRightToLeft: Bool { direction == .rightToLeft }
    }

    struct Paragraph {
        let range: NSRange
        var format: Format
    }

    private static let strongCharacter = try! NSRegularExpression(pattern: #"([\p{bc=R}\p{bc=AL}])|\p{bc=L}"#)
    private static let arabicScript = try! NSRegularExpression(pattern: #"\p{sc=Arabic}"#)

    let paragraphs: [Paragraph]
    private let indexesByStart: [Int: Int]
    private let trailingFormat: Format

    init(source: String, document: MarkdownDocument, direction: WritingDirection) {
        let text = source as NSString
        let fixedDirection: NSWritingDirection? = switch direction {
        case .automatic: nil
        case .leftToRight: .leftToRight
        case .rightToLeft: .rightToLeft
        }

        var prefixEnds: [Int: Int] = [:]
        var code = IndexSet()
        for element in document.elements {
            switch element.style {
            case .heading?, .list?, .quote?:
                if let prefix = element.syntax.first, prefix.location == element.source.location {
                    prefixEnds[element.source.location] = NSMaxRange(prefix)
                }
            case .codeBlock?:
                code.insert(integersIn: element.source.location..<NSMaxRange(element.source))
            default:
                break
            }
        }

        var paragraphs: [Paragraph] = []
        var indexes: [Int: Int] = [:]
        var start = 0
        while start < text.length {
            var end = start
            var contentEnd = start
            text.getParagraphStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: start, length: 0))
            let contentStart = min(prefixEnds[start] ?? start, contentEnd)
            let content = NSRange(location: contentStart, length: contentEnd - contentStart)
            let isCode = code.contains(start)
            let hasArabic = Self.arabicScript.firstMatch(in: source, range: content) != nil
            let natural = fixedDirection ?? Self.naturalDirection(in: source, range: content)
            let base: NSWritingDirection = isCode ? .leftToRight : natural ?? (hasArabic ? .rightToLeft : .natural)
            indexes[start] = paragraphs.count
            paragraphs.append(Paragraph(range: NSRange(location: start, length: end - start),
                                        format: Format(direction: base, usesPersianFont: hasArabic, isCode: isCode)))
            start = end
        }

        for quote in document.quoteBlocks {
            guard let first = indexes[quote.source.location], paragraphs[first].format.direction == .natural else { continue }
            for paragraph in paragraphs.dropFirst(first + 1) {
                guard NSLocationInRange(paragraph.range.location, quote.source) else { break }
                if paragraph.format.direction != .natural {
                    paragraphs[first].format.direction = paragraph.format.direction
                    break
                }
            }
        }

        var precedingDirection = fixedDirection ?? .leftToRight
        for index in paragraphs.indices {
            if paragraphs[index].format.direction == .natural { paragraphs[index].format.direction = precedingDirection }
            if !paragraphs[index].format.isCode { precedingDirection = paragraphs[index].format.direction }
        }
        self.paragraphs = paragraphs
        indexesByStart = indexes
        trailingFormat = Format(direction: precedingDirection)
    }

    func format(at location: Int, in text: NSString) -> Format {
        let range = text.paragraphRange(for: NSRange(location: min(location, text.length), length: 0))
        guard let index = indexesByStart[range.location] else { return trailingFormat }
        return paragraphs[index].format
    }

    static func naturalDirection(in text: String) -> NSWritingDirection? {
        naturalDirection(in: text, range: NSRange(location: 0, length: text.utf16.count))
    }

    private static func naturalDirection(in text: String, range: NSRange) -> NSWritingDirection? {
        guard let match = strongCharacter.firstMatch(in: text, range: range) else { return nil }
        return match.range(at: 1).location == NSNotFound ? .leftToRight : .rightToLeft
    }
}
