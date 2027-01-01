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

@MainActor
@Observable
final class SlashCommandMenu {
    struct Query: Equatable {
        let range: NSRange
        let text: String
    }

    private(set) var query: Query?
    private(set) var anchor: CGRect = .zero
    private(set) var selectedIndex = 0

    @ObservationIgnored var perform: ((SlashCommand, NSRange) -> Void)?
    @ObservationIgnored private var dismissedLocation: Int?

    static func query(in source: String, at selection: NSRange) -> Query? {
        let text = source as NSString
        guard selection.length == 0, selection.location > 0, selection.location <= text.length else { return nil }

        var lineStart = 0
        var lineEnd = 0
        text.getLineStart(&lineStart, end: nil, contentsEnd: &lineEnd, for: selection)
        guard selection.location == lineEnd else { return nil }
        let line = text.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))
        let indent = line.prefix { $0 == " " || $0 == "\t" }.utf16.count
        let command = line.dropFirst(indent)
        guard command.first == "/" else { return nil }
        let filter = command.dropFirst()
        guard filter.count <= 30, filter.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }) else {
            return nil
        }
        let start = lineStart + indent
        return Query(range: NSRange(location: start, length: selection.location - start), text: String(filter))
    }

    var matches: [SlashCommand] {
        let terms = query?.text.split(whereSeparator: \.isWhitespace) ?? []
        return SlashCommand.allCases.filter { command in
            (command != .metadata || query?.range.location == 0) &&
                terms.allSatisfy { command.rawValue.localizedCaseInsensitiveContains(String($0)) }
        }
    }

    func update(_ next: Query?, at rectangle: CGRect) {
        guard let next else {
            if query != nil { query = nil }
            dismissedLocation = nil
            return
        }
        guard next.range.location != dismissedLocation else { return }
        if query != next {
            query = next
            selectedIndex = 0
        }
        reposition(to: rectangle)
    }

    func reposition(to rectangle: CGRect) {
        guard query != nil, rectangle != anchor, rectangle.height > 0 else { return }
        anchor = rectangle
    }

    func moveSelection(by offset: Int) {
        guard !matches.isEmpty else { return }
        selectedIndex = max(0, min(matches.count - 1, selectedIndex + offset))
    }

    @discardableResult
    func chooseSelected() -> Bool {
        guard matches.indices.contains(selectedIndex) else { return false }
        return choose(matches[selectedIndex])
    }

    @discardableResult
    func choose(_ command: SlashCommand) -> Bool {
        guard let range = query?.range, let perform else { return false }
        dismiss()
        perform(command, range)
        return true
    }

    func dismiss() {
        dismissedLocation = query?.range.location
        query = nil
    }
}

extension NSRange {
    /// The note may have become shorter since the range was saved.
    func clamped(toLength length: Int) -> NSRange {
        let start = Swift.min(location, length)
        return NSRange(location: start, length: Swift.min(self.length, length - start))
    }
}

struct NoteWritingSurface: View {
    let source: String
    let imageDirectory: URL
    let preferences: EditorPreferences
    var outline: HeadingOutline?
    var headingRequest: NoteHeadingRequest?
    var openNoteLink: ((String, String?) -> Void)?
    var finder: NoteFindSession?
    /// Lets the text scroll behind the toolbar and other bars around the editor.
    var scrollsUnderBars = false
    /// Where the insertion point starts.
    var savedSelection: NSRange?
    var onSelectionChange: ((NSRange) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?
    let onChange: (String) -> Void

    @State private var slashMenu = SlashCommandMenu()
    @State private var localFinder = NoteFindSession()
    @Environment(\.colorScheme) private var colorScheme

    private var activeFinder: NoteFindSession { finder ?? localFinder }

    var body: some View {
        GeometryReader { geometry in
            let safeArea = scrollsUnderBars ? geometry.safeAreaInsets : EdgeInsets()
            let insets = VerticalInsets(top: safeArea.top, bottom: safeArea.bottom)
            WritingEditor(
                source: source, imageDirectory: imageDirectory,
                font: preferences.font, headingFont: preferences.headingFont, codeFont: preferences.codeFont,
                width: preferences.width, theme: preferences.theme.resolved(for: colorScheme),
                writingDirection: preferences.writingDirection,
                dimsParagraphs: preferences.dimsParagraphs, typewriterMode: preferences.typewriterMode,
                slashMenu: slashMenu, outline: outline, headingRequest: headingRequest, openNoteLink: openNoteLink,
                finder: activeFinder, findMatch: activeFinder.match,
                barInsets: insets, savedSelection: savedSelection, onSelectionChange: onSelectionChange,
                onShortcut: performShortcut, onChange: onChange
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .barFade(preferences.theme.palette.paper, insets: insets)
            .overlay(alignment: .topLeading) {
                if slashMenu.query != nil {
                    SlashCommandPopover(menu: slashMenu, palette: preferences.theme.palette)
                }
            }
            .ignoresSafeArea(.container, edges: scrollsUnderBars ? VerticalInsets.edges : [])
        }
        #if os(iOS)
        .bar(edge: .top) {
            if activeFinder.isPresented { NoteFindBar(finder: activeFinder, palette: preferences.theme.palette) }
        }
        #endif
        .onChange(of: source) { _, _ in
            if activeFinder.isPresented { activeFinder.update(source: source) }
        }
        .onChange(of: activeFinder.query) { _, _ in
            if activeFinder.isPresented { activeFinder.update(source: source, reset: true) }
        }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        switch shortcut {
        case .find:
            slashMenu.dismiss()
            activeFinder.open()
            activeFinder.update(source: source)
        case .findNext, .findPrevious:
            guard activeFinder.isPresented, !activeFinder.query.isEmpty else { return performShortcut(.find) }
            activeFinder.advance(forward: shortcut == .findNext)
        default:
            return onShortcut?(shortcut) ?? false
        }
        return true
    }
}

private struct SlashCommandPopover: View {
    let menu: SlashCommandMenu
    let palette: EditorPalette

    var body: some View {
        GeometryReader { geometry in
            let commands = menu.matches
            let width = min(236, max(1, geometry.size.width - 14))
            let height = CGFloat(max(1, min(6, commands.count))) * 34 + 10
            let x = min(max(7, menu.anchor.minX), max(7, geometry.size.width - width - 7))
            let below = menu.anchor.maxY + 6
            let y = below + height <= geometry.size.height
                ? below
                : max(6, menu.anchor.minY - height - 6)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if commands.isEmpty {
                            Text("No matching commands")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.secondary)
                                .frame(height: 34)
                        }
                        ForEach(Array(commands.enumerated()), id: \.element) { index, command in
                            let selected = index == menu.selectedIndex
                            Button {
                                menu.choose(command)
                            } label: {
                                Lucide.label(command.rawValue, command.symbol)
                                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                                    .foregroundStyle(selected ? palette.accent : palette.ink)
                                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                                    .padding(.leading, 7)
                                    .background(
                                        selected ? palette.selected : .clear,
                                        in: RoundedRectangle(cornerRadius: 9)
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .id(command)
                        }
                    }
                    .padding(5)
                }
                .scrollIndicators(.hidden)
                .onChange(of: menu.selectedIndex) { _, index in
                    if commands.indices.contains(index) { proxy.scrollTo(commands[index]) }
                }
            }
            .frame(width: width, height: height)
            .floatingSurface(palette)
            .position(x: x + width / 2, y: y + height / 2)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Markdown commands")
        }
    }
}
