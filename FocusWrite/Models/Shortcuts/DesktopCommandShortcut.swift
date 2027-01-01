#if os(macOS)
import SwiftUI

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
