import SwiftUI

/// The context menu of a note in the list.
struct NoteMenu: View {
    let note: Note
    let actions: NoteActions
    let openMiniEditor: ((UUID) -> Void)?

    private var store: NotesStore { actions.store }

    var body: some View {
        let status = store.status(for: note.id)
        if status.deletedAt != nil {
            restoreButton("Restore Note")
            Button(role: .destructive) {
                actions.removal = .permanentlyDelete(note)
            } label: {
                Lucide.label("Delete Permanently…", "trash")
            }
        } else {
            if let openMiniEditor {
                Button { openMiniEditor(note.id) } label: { Lucide.label("Mini Editor", "app-window") }
                Divider()
            }
            if status == .active {
                if actions.canOrganize {
                    folderMenu
                    Button { actions.editTags(of: note) } label: { Lucide.label("Edit Tags…", "tag") }
                    if store.dailyNoteDay(for: note.id) != nil {
                        Button { actions.changeDate(of: note) } label: { Lucide.label("Change Date…", "calendar-days") }
                    }
                    Divider()
                }
                Button { actions.archive(note) } label: { Lucide.label("Archive Note", "archive") }
            } else {
                restoreButton("Unarchive Note")
            }
            Button(role: .destructive) {
                actions.removal = .moveToTrash(note)
            } label: {
                Lucide.label("Move to Trash", "trash")
            }
        }
    }

    private func restoreButton(_ title: String) -> some View {
        Button { actions.restore(note) } label: { Lucide.label(title, "undo-2") }
    }

    private var folderMenu: some View {
        Menu {
            let current = store.folderID(for: note.id)
            Button {
                store.moveNote(note.id, to: nil)
            } label: {
                Lucide.label(store.dailyNoteDay(for: note.id) == nil ? "Unfiled" : "No Folder", current == nil ? "check" : "inbox")
            }
            ForEach(store.folders) { folder in
                Button {
                    store.moveNote(note.id, to: folder.id)
                } label: {
                    Lucide.label(store.folderPath(for: folder), current == folder.id ? "check" : "folder")
                }
            }
        } label: {
            Lucide.label("Move to Folder", "folder")
        }
    }
}
