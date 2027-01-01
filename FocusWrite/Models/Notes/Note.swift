import Foundation

struct Note: Identifiable {
    static let initialText = "# "

    /// New notes hold only a heading, so writing starts after it.
    static func startsAtEnd(_ text: String) -> Bool {
        text == initialText || (text.hasPrefix("# ") && text.hasSuffix("\n\n") && !text.dropLast(2).contains(where: \.isNewline))
    }

    let id: UUID
    let fileName: String
    var text: String
    let created: Date
    var modified: Date

    var title: String {
        let metadata = MarkdownMetadata.read(from: text)
        if let title = metadata?.title { return title }
        let body = metadata.map { (text as NSString).substring(from: NSMaxRange($0.source)) } ?? text
        for line in body.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let hashes = trimmed.prefix(while: { $0 == "#" })
            let content = trimmed.dropFirst(hashes.count)
            let isHeading = (1...6).contains(hashes.count) && (content.isEmpty || content.first?.isWhitespace == true)
            let title = isHeading ? content.trimmingCharacters(in: .whitespaces) : trimmed
            if !title.isEmpty { return title }
        }
        return "Untitled"
    }
}
