#if os(macOS)
import AppKit
import Carbon.HIToolbox

struct DesktopShortcut: Codable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String

    var label: String {
        let modifierLabels = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return modifierLabels.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }.joined() + key
    }

    func matches(_ other: Self) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    static func capture(_ event: NSEvent) -> Self? {
        let flags = event.modifierFlags
        guard !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }

        let key: String
        switch Int(event.keyCode) {
        case kVK_Space: key = "Space"
        case kVK_Tab: key = "Tab"
        case kVK_Return, kVK_ANSI_KeypadEnter: key = "Return"
        case kVK_Delete: key = "Delete"
        case kVK_Escape: key = "Esc"
        case kVK_LeftArrow: key = "←"
        case kVK_RightArrow: key = "→"
        case kVK_UpArrow: key = "↑"
        case kVK_DownArrow: key = "↓"
        default:
            guard let characters = event.charactersIgnoringModifiers, characters.count == 1,
                  let scalar = characters.unicodeScalars.first else { return nil }
            let value = Int(scalar.value)
            if (NSF1FunctionKey...NSF20FunctionKey).contains(value) {
                key = "F\(value - NSF1FunctionKey + 1)"
            } else {
                guard !CharacterSet.controlCharacters.contains(scalar), !(0xF700...0xF8FF).contains(value) else { return nil }
                key = characters.uppercased()
            }
        }
        return DesktopShortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
    }
}
#endif
