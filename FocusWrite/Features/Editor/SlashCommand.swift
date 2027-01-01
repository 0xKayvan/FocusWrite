import SwiftUI

enum SlashCommand: String, CaseIterable, Identifiable {
    case heading = "Heading 1"
    case subheading = "Heading 2"
    case bullet = "Bullet List"
    case numbered = "Numbered List"
    case checklist = "Checklist"
    case quote = "Quote"
    case callout = "Callout"
    case code = "Code Block"
    case table = "Table"
    case link = "Link"
    case image = "Image"
    case divider = "Divider"
    case math = "Math Block"
    case footnote = "Footnote"
    case highlight = "Highlight"
    case definition = "Definition List"
    case metadata = "Front Matter"
    case details = "Collapsible Block"
    case diagram = "Mermaid Diagram"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .heading, .subheading: "heading-1"
        case .bullet: "list"
        case .numbered: "list-ordered"
        case .checklist: "list-checks"
        case .quote: "quote"
        case .callout: "info"
        case .code: "code-xml"
        case .table: "table"
        case .link: "link"
        case .image: "image"
        case .divider: "minus"
        case .math: "square-function"
        case .footnote: "list-end"
        case .highlight: "highlighter"
        case .definition: "book-text"
        case .metadata: "list-tree"
        case .details: "square-chevron-right"
        case .diagram: "workflow"
        }
    }

    var snippet: (text: String, selection: NSRange) {
        switch self {
        case .heading: return atEnd("# ")
        case .subheading: return atEnd("## ")
        case .bullet: return atEnd("- ")
        case .numbered: return atEnd("1. ")
        case .checklist: return atEnd("- [ ] ")
        case .quote: return atEnd("> ")
        case .callout: return atEnd("> [!NOTE]\n> ")
        case .code: return ("```\n\n```", NSRange(location: 4, length: 0))
        case .table: return ("| Column 1 | Column 2 |\n| --- | --- |\n|  |  |", NSRange(location: 2, length: 8))
        case .link: return ("[Link](https://)", NSRange(location: 7, length: 8))
        case .image: return ("![Image](https://)", NSRange(location: 9, length: 8))
        case .divider: return atEnd("---\n")
        case .math: return ("$$\n\n$$", NSRange(location: 3, length: 0))
        case .footnote: return atEnd("[^note]\n\n[^note]: ")
        case .highlight: return ("==highlight==", NSRange(location: 2, length: 9))
        case .definition: return ("Term\n: Definition", NSRange(location: 0, length: 4))
        case .metadata: return ("---\ntitle: Untitled\ntags: []\n---\n\n", NSRange(location: 11, length: 8))
        case .details: return ("<details>\n<summary>Summary</summary>\n\nDetails go here.\n\n</details>", NSRange(location: 19, length: 7))
        case .diagram: return ("```mermaid\nflowchart LR\n    A --> B\n```", NSRange(location: 28, length: 7))
        }
    }

    private func atEnd(_ text: String) -> (String, NSRange) {
        (text, NSRange(location: text.utf16.count, length: 0))
    }
}
