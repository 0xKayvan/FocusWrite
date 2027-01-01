import SwiftUI

/// The selected note with its tags and status, or what shows when there is none.
struct NoteEditorView: View {
    let model: NoteEditorViewModel
    let preferences: EditorPreferences
    let browse: (NoteTag) -> Void
    let onShortcut: (WritingShortcut) -> Bool

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .bar(edge: .bottom) {
                VStack(spacing: 0) {
                    if let note = model.noteWithTags {
                        NoteTagStrip(tags: model.tags(of: note), icon: model.icon, canAdd: model.canOrganize, palette: palette,
                                     browse: browse) { tag in
                            model.actions.removeTag(tag, from: note.id)
                        } add: {
                            model.actions.editTags(of: note)
                        }
                    }
                    NoteStatusBar(model: model, palette: palette)
                }
            }
            .background(palette.paper.ignoresSafeArea())
            .onGeometryChange(for: NoteToolbarRoom.Fit.self) { .init(available: $0.size.width - 60) } action: { model.toolbarRoom.fit = $0 }
    }

    @ViewBuilder private var content: some View {
        switch model.content {
        case .note(let note):
            NoteWritingSurface(
                source: note.text,
                imageDirectory: model.imageDirectory,
                preferences: preferences,
                outline: model.outline(for: note),
                headingRequest: model.headingRequest(in: note),
                openNoteLink: model.openLink,
                finder: model.finder, scrollsUnderBars: true,
                savedSelection: model.savedSelection(in: note), onSelectionChange: { model.saveSelection($0, in: note) },
                onShortcut: onShortcut
            ) { text in
                model.updateText(text, of: note)
            }
            .id(note.id)
        case .trashedNote(let note, let expiration):
            ContentUnavailableView {
                Lucide.label("Note in Trash", "trash", size: 42)
            } description: {
                Text("Scheduled for permanent deletion on \(expiration, format: .dateTime.month(.wide).day().year()).")
            } actions: {
                Button { model.actions.restore(note) } label: { Lucide.label("Restore Note", "undo-2") }
                Button("Delete Permanently…", role: .destructive) { model.actions.removal = .permanentlyDelete(note) }
            }
        case .emptyTrash:
            ContentUnavailableView {
                Lucide.label("Trash is empty", "trash", size: 42)
            } description: {
                Text("Deleted notes stay here for 30 days.")
            }
        case .emptyArchive:
            ContentUnavailableView {
                Lucide.label("No archived notes", "archive", size: 42)
            }
        case .noNote:
            noNote
        }
    }

    private var noNote: some View {
        VStack(spacing: 12) {
            if let title = model.emptyScopeTitle {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(palette.secondary)
            }
            if model.showsDailyNotes {
                Button(action: model.actions.openTodaysNote) { Lucide.label(model.actions.todaysNoteTitle, "calendar-plus") }
                    .disabled(!model.actions.canOrganize)
            } else {
                Button(action: model.actions.createNote) { Lucide.label("New Note", "notebook-pen") }
            }
        }
    }
}
