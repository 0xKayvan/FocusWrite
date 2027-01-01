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
            SettingsView(preferences: desktop.preferences, desktop: desktop.settings)
        }
        #else
        WindowGroup { WorkspaceView(store: store, preferences: preferences) }
        #endif
    }
}
