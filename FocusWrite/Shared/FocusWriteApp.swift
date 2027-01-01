import SwiftUI

@main
struct FocusWriteApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(DesktopController.self) private var desktop
    @State private var showsFontPicker = false
    #else
    @State private var store = NotesStore()
    @State private var preferences = EditorPreferences()
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("FocusWrite", id: "editor") {
            WorkspaceView(store: desktop.store, preferences: desktop.preferences, showsFontPicker: $showsFontPicker,
                          openMiniEditor: desktop.showMiniEditor)
                .frame(minWidth: 668, minHeight: 420)
                .background { DesktopWindowAttachment(desktop: desktop).allowsHitTesting(false) }
        }
        .defaultSize(width: 1080, height: 720)
        .windowToolbarStyle(.unified)
        // Files open in mini editors, not in this window.
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(action: desktop.store.createNote) { Lucide.label("New Note", "notebook-pen") }
                    .keyboardShortcut(DesktopCommandShortcut.newNote.shortcut)
                Button(action: desktop.showTodaysNote) { Lucide.label("Today’s Note", "calendar-plus") }
                    .keyboardShortcut(DesktopCommandShortcut.todaysNote.shortcut)
                Button(action: desktop.newMiniNote) { Lucide.label("New Mini Note", "app-window") }
            }

            WritingCommands(desktop: desktop, preferences: desktop.preferences, showsFontPicker: $showsFontPicker)
        }

        Settings {
            SettingsView(preferences: desktop.preferences, desktop: desktop)
        }
        #else
        WindowGroup { WorkspaceView(store: store, preferences: preferences) }
        #endif
    }
}

#if os(macOS)
private struct WritingCommands: Commands {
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
