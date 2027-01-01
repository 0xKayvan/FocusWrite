#if os(macOS)
import SwiftUI

struct WritingCommands: Commands {
    let desktop: DesktopController
    @Bindable var preferences: EditorPreferences
    @Binding var showsFontPicker: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        let _ = desktop.connectWindowActions(openEditor: { openWindow(id: "editor") }, openSettings: { openSettings() })
        CommandMenu("Writing") {
            Toggle("Show Sidebars", isOn: $preferences.showsSidebar)
                .keyboardShortcut(DesktopCommandShortcut.sidebar.shortcut)

            Picker("Writing Width", selection: $preferences.width) {
                ForEach(WritingWidth.allCases) { width in
                    Text(width.rawValue).tag(width)
                }
            }

            Divider()

            Button("Choose Font…") { showsFontPicker = true }
                .keyboardShortcut(DesktopCommandShortcut.chooseFont.shortcut)
            Button("Increase Font Size") { preferences.changeFontSizes(by: 1) }
                .keyboardShortcut(DesktopCommandShortcut.increaseFontSize.shortcut)
            Button("Decrease Font Size") { preferences.changeFontSizes(by: -1) }
                .keyboardShortcut(DesktopCommandShortcut.decreaseFontSize.shortcut)
            Button("Reset Font Size") { preferences.resetFontSizes() }
                .keyboardShortcut(DesktopCommandShortcut.resetFontSize.shortcut)

            Divider()

            Toggle("Paragraph Focus", isOn: $preferences.dimsParagraphs)
                .keyboardShortcut(DesktopCommandShortcut.paragraphFocus.shortcut)
            Toggle("Typewriter Mode", isOn: $preferences.typewriterMode)
                .keyboardShortcut(DesktopCommandShortcut.typewriter.shortcut)
        }
    }
}
#endif
