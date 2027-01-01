#if os(macOS)
import SwiftUI

/// Sits beside the toolbar buttons of the note list. When the library is closed, the window controls take that space and the
/// title moves below them.
struct NoteListTitle: View {
    let store: NotesStore
    let preferences: EditorPreferences
    let allowsLibrary: Bool
    let animates: Bool

    private static let toolbarHeight: CGFloat = 52
    private static let buttonsWidth: CGFloat = 84

    private var icon: String? {
        switch store.scope {
        case .folder: "folder-open"
        case .tag(let tag): store.tagIcon(for: tag)
        default: nil
        }
    }

    var body: some View {
        // Hiding both sidebars keeps the title where it is while they slide away.
        let isInToolbar = preferences.showsLibrarySidebar && allowsLibrary
        ColumnTitle(title: store.scopeTitle, icon: icon)
            .padding(.trailing, isInToolbar ? Self.buttonsWidth : 0)
            .padding(.bottom, isInToolbar ? 0 : 4)
            .frame(height: isInToolbar ? Self.toolbarHeight : nil)
            .padding(.top, isInToolbar ? -Self.toolbarHeight : 0)
            .animation(animates ? .easeInOut(duration: 0.25) : nil, value: isInToolbar)
            // The button beside the editor moves over the title when the sidebars close.
            .opacity(preferences.showsSidebar ? 1 : 0)
            .animation(animates ? .easeOut(duration: 0.1) : nil, value: preferences.showsSidebar)
    }
}
#endif
