#if os(macOS)
import AppKit
import Carbon.HIToolbox

enum DesktopAction: String, CaseIterable, Identifiable {
    case openEditor = "Open FocusWrite"
    case newMiniNote = "New Mini Note"

    var id: Self { self }

    var defaultShortcut: DesktopShortcut {
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        switch self {
        case .openEditor: return DesktopShortcut(keyCode: UInt32(kVK_ANSI_F), modifiers: modifiers, key: "F")
        case .newMiniNote: return DesktopShortcut(keyCode: UInt32(kVK_ANSI_N), modifiers: modifiers, key: "N")
        }
    }
}
#endif
