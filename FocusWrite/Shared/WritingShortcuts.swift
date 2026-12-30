import SwiftUI

enum WritingShortcut: Hashable {
    case find, findNext, findPrevious, searchNotes, quickOpen, contents
    case bold, italic, link, heading(Int), task, indent(Bool)
    case moveHeading(forward: Bool), foldHeading(Bool)

    enum Group: String, CaseIterable {
        case search = "Search and Open"
        case editing = "Editing"
        case outline = "Headings and Outline"
    }

    var group: Group {
        switch self {
        case .find, .findNext, .findPrevious, .searchNotes, .quickOpen: .search
        case .bold, .italic, .link, .heading, .task, .indent: .editing
        case .contents, .moveHeading, .foldHeading: .outline
        }
    }

    var title: String {
        switch self {
        case .find: "Find in Note"
        case .findNext: "Find Next"
        case .findPrevious: "Find Previous"
        case .searchNotes: "Search All Notes"
        case .quickOpen: "Open Note by Title"
        case .contents: "Toggle Table of Contents"
        case .bold: "Bold"
        case .italic: "Italic"
        case .link: "Insert Markdown Link"
        case .heading(let level): "Heading \(level)"
        case .task: "Toggle Checklist Item"
        case .indent(let deeper): deeper ? "Indent List Item" : "Outdent List Item"
        case .moveHeading(let forward): forward ? "Next Heading" : "Previous Heading"
        case .foldHeading(let collapsed): collapsed ? "Collapse Heading" : "Expand Heading"
        }
    }

    struct Binding {
        let action: WritingShortcut
        let key: KeyEquivalent
        let modifiers: EventModifiers
        var shortcut: KeyboardShortcut { KeyboardShortcut(key, modifiers: modifiers) }

        init(_ action: WritingShortcut, _ key: KeyEquivalent, _ modifiers: EventModifiers = .command) {
            self.action = action
            self.key = key
            self.modifiers = modifiers
        }
    }

    var keyboardShortcut: KeyboardShortcut? { Self.bindings.first { $0.action == self }?.shortcut }

    static let bindings: [Binding] = [
        .init(.find, "f"), .init(.findNext, "g"), .init(.findPrevious, "g", [.command, .shift]),
        .init(.searchNotes, "f", [.command, .shift]), .init(.quickOpen, "o", [.command, .shift]),
        .init(.contents, "o", [.command, .option]),
        .init(.bold, "b"), .init(.italic, "i"), .init(.link, "k"), .init(.task, .return),
        .init(.indent(true), .tab, []), .init(.indent(false), .tab, .shift),
        .init(.moveHeading(forward: false), .upArrow, [.command, .option]),
        .init(.moveHeading(forward: true), .downArrow, [.command, .option]),
        .init(.foldHeading(true), .leftArrow, [.command, .option]),
        .init(.foldHeading(false), .rightArrow, [.command, .option])
    ] + (1...6).map { .init(.heading($0), KeyEquivalent(Character(String($0))), [.command, .option]) }
}

extension KeyboardShortcut {
    static let noteUndo = KeyboardShortcut("z")
    static let noteRedo = KeyboardShortcut("z", modifiers: [.command, .shift])

    private var modifierLabels: [(symbol: String, name: String)] {
        let labels: [(EventModifiers, String, String)] = [
            (.control, "⌃", "Control"), (.option, "⌥", "Option"),
            (.shift, "⇧", "Shift"), (.command, "⌘", "Command")
        ]
        return labels.compactMap { modifiers.contains($0.0) ? ($0.1, $0.2) : nil }
    }

    var displayLabel: String {
        modifierLabels.map(\.symbol).joined() + (arrow?.symbol ?? keyName)
    }

    var spokenLabel: String {
        (modifierLabels.map(\.name) + [arrow?.name ?? keyName]).joined(separator: " ")
    }

    private var arrow: (symbol: String, name: String)? {
        switch key {
        case .upArrow: ("↑", "Up Arrow")
        case .downArrow: ("↓", "Down Arrow")
        case .leftArrow: ("←", "Left Arrow")
        case .rightArrow: ("→", "Right Arrow")
        default: nil
        }
    }

    private var keyName: String {
        switch key {
        case .return: "Return"
        case .tab: "Tab"
        case .escape: "Escape"
        default: String(key.character).uppercased()
        }
    }
}

#if os(macOS)
enum DesktopCommandShortcut: String, CaseIterable {
    case newNote = "New Note"
    case todaysNote = "Today’s Note"
    case sidebar = "Toggle Sidebars"
    case chooseFont = "Choose Font"
    case increaseFontSize = "Increase Font Size"
    case decreaseFontSize = "Decrease Font Size"
    case resetFontSize = "Reset Font Size"
    case paragraphFocus = "Toggle Paragraph Focus"
    case typewriter = "Toggle Typewriter Mode"
    case settings = "Open Settings"

    var shortcut: KeyboardShortcut {
        switch self {
        case .newNote: KeyboardShortcut("n")
        case .todaysNote: KeyboardShortcut("d", modifiers: [.command, .shift])
        case .sidebar: KeyboardShortcut("/")
        case .chooseFont: KeyboardShortcut("t")
        case .increaseFontSize: KeyboardShortcut("=")
        case .decreaseFontSize: KeyboardShortcut("-")
        case .resetFontSize: KeyboardShortcut("0")
        case .paragraphFocus: KeyboardShortcut("p", modifiers: [.command, .shift])
        case .typewriter: KeyboardShortcut("t", modifiers: [.command, .shift])
        case .settings: KeyboardShortcut(",")
        }
    }
}
#endif
