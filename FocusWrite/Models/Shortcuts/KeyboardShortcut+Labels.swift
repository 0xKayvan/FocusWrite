import SwiftUI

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
