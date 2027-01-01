#if os(macOS)
import AppKit
import SwiftUI

struct MiniEditorView: View {
    let noteID: UUID
    let store: NotesStore
    let preferences: EditorPreferences
    let openNoteLink: (String, String?) -> Void
    let openSearchResult: (Note, String?) -> Void
    let onDeletion: () -> Void
    let onTitleChange: (String) -> Void
    @State private var librarySearch: NoteLibrarySearchMode?

    private var note: Note? { store.editableNote(noteID) }

    var body: some View {
        Group {
            if let note {
                MiniWritingSurface(source: note.text, imageDirectory: store.directory, preferences: preferences,
                                   openNoteLink: openNoteLink, onShortcut: performShortcut) {
                    store.updateText($0, for: noteID)
                }
            }
        }
        .miniEditorStyle(preferences.theme)
        .sheet(item: $librarySearch) { mode in
            NoteLibrarySearchView(notes: store.activeNotes, mode: mode, palette: preferences.theme.palette) { note, query in
                DispatchQueue.main.async { openSearchResult(note, query) }
            }
            .closesOnOutsideClick()
        }
        .onChange(of: note?.title) { _, title in
            if let title { onTitleChange(title) }
            else { onDeletion() }
        }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        switch shortcut {
        case .searchNotes: librarySearch = .allNotes
        case .quickOpen: librarySearch = .titles
        default: return false
        }
        return true
    }
}
#endif
