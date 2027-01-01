#if os(macOS)
import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutRecordingSheet: View {
    let desktop: DesktopController
    let action: DesktopAction
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    private var palette: EditorPalette { desktop.preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(action.rawValue)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Press a key combination that includes Control, Option, or Command.")
                .foregroundStyle(palette.secondary)
            if let error {
                Text(error).foregroundStyle(palette.ink)
            }

            HStack {
                Button("Use Default") { save(action.defaultShortcut) }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 350)
        .foregroundStyle(palette.ink)
        .background {
            ShortcutInputView { event in
                if event.keyCode == UInt16(kVK_Escape), event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                    dismiss()
                } else if let shortcut = DesktopShortcut.capture(event) {
                    save(shortcut)
                } else {
                    error = "Use a modifier and another key."
                }
            }
        }
        .onAppear { desktop.shortcutInput = save }
        .onDisappear { desktop.shortcutInput = nil }
    }

    private func save(_ shortcut: DesktopShortcut) {
        error = desktop.setShortcut(shortcut, for: action)
        if error == nil { dismiss() }
    }
}
#endif
