import Observation
import SwiftUI

/// What people can do with notes from the library, the note list and the editor, and the alerts and sheets that belong to it.
@MainActor
@Observable
final class NoteActions {
    enum Removal {
        case moveToTrash(Note)
        case permanentlyDelete(Note)
        case emptyTrash([UUID])

        var title: String {
            switch self {
            case .moveToTrash: "Move to Trash"
            case .permanentlyDelete: "Delete Permanently"
            case .emptyTrash: "Empty Trash"
            }
        }

        var message: String {
            switch self {
            case .moveToTrash(let note): "“\(note.title)” will be permanently deleted after 30 days in Trash."
            case .permanentlyDelete(let note): "“\(note.title)” will be permanently deleted."
            case .emptyTrash: "Every note currently in Trash will be permanently deleted."
            }
        }
    }

    let store: NotesStore
    let preferences: EditorPreferences

    /// What an alert is asking to delete.
    var removal: Removal?
    var error: String?
    var noteWithOpenTags: Note?
    var noteWithOpenDate: Note?
    /// The column on screen where there is only room for one.
    var compactColumn = NavigationSplitViewColumn.detail
    private(set) var today = DailyNoteDay()

    init(store: NotesStore, preferences: EditorPreferences) {
        self.store = store
        self.preferences = preferences
    }

    private var sort: NoteListSort { preferences.noteListSort }

    /// Whether folders, tags and daily notes can change. They can’t if their file is damaged.
    var canOrganize: Bool { store.organizationLoadError == nil }

    func updateToday() { today = DailyNoteDay() }

    // MARK: - Opening and creating

    func open(_ note: Note) {
        store.select(note.id)
        compactColumn = .detail
    }

    func browse(_ scope: NoteScope) {
        store.browse(scope, sort: sort)
        compactColumn = .content
    }

    func createNote() {
        store.createNote()
        compactColumn = .detail
    }

    var todaysNoteTitle: String {
        store.dailyNoteID(for: today) == nil ? "New Daily Note" : "Open Today’s Note"
    }

    func openTodaysNote() {
        store.openDailyNote()
        compactColumn = .detail
    }

    // MARK: - Organizing

    func editTags(of note: Note) {
        guard store.status(for: note.id) == .active else { return }
        noteWithOpenTags = note
    }

    func removeTag(_ tag: NoteTag, from id: UUID) {
        perform { try store.setTags(store.tags(for: id).filter { $0 != tag }, for: id) }
    }

    func changeDate(of note: Note) {
        noteWithOpenDate = note
    }

    // MARK: - Archive and Trash

    func archive(_ note: Note) {
        perform { try store.archiveNote(note.id, sort: sort) }
    }

    func restore(_ note: Note) {
        perform { try store.restoreNote(note.id, sort: sort) }
    }

    func confirm(_ removal: Removal) {
        perform {
            switch removal {
            case .moveToTrash(let note): try store.deleteNote(note.id, sort: sort)
            case .permanentlyDelete(let note): try store.permanentlyDeleteNotes([note.id], sort: sort)
            case .emptyTrash(let ids): try store.permanentlyDeleteNotes(ids, sort: sort)
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { self.error = error.localizedDescription }
    }
}
