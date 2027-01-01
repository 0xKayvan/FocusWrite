import SwiftUI

struct NoteListWidth: ViewModifier {
    let preferences: EditorPreferences
    let allowsLibrary: Bool

    private var minimum: CGFloat {
        #if os(macOS)
        // Without the library, the window controls and the library button sit beside the note list's own buttons.
        if !preferences.showsLibrarySidebar || !allowsLibrary { return 228 }
        #endif
        return 200
    }

    func body(content: Content) -> some View {
        content.navigationSplitViewColumnWidth(min: minimum, ideal: max(minimum, preferences.initialNoteListWidth), max: 420)
    }
}
