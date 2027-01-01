import Foundation
import Observation

/// The selected note, with what the editor shows around it.
@MainActor
@Observable
final class NoteEditorViewModel {
    /// What takes the place of the editor.
    enum Content {
        case note(Note)
        case trashedNote(Note, expiration: Date)
        case emptyTrash, emptyArchive, noNote
    }

    struct Status {
        enum Retry { case saving, emptyingTrash }

        let text: String
        let icon: String
        var details: String?
        var retry: Retry?
    }

    private static let dayFormat = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()

    let actions: NoteActions
    let finder = NoteFindSession()
    let toolbarRoom = NoteToolbarRoom()
    private let outlines = NoteOutlines()
    private var store: NotesStore { actions.store }

    init(actions: NoteActions) {
        self.actions = actions
    }

    var note: Note? { store.selectedNote }
    var isInTrash: Bool { store.scope == .trash }
    var canEdit: Bool { !isInTrash && note != nil }
    var imageDirectory: URL { store.directory }

    var content: Content {
        if isInTrash {
            guard let note, let expiration = store.trashExpirationDate(for: note.id) else { return .emptyTrash }
            return .trashedNote(note, expiration: expiration)
        }
        if let note { return .note(note) }
        return store.scope == .archive ? .emptyArchive : .noNote
    }

    /// Daily notes that were renamed show their day before the title.
    var title: String {
        guard let note else { return store.scopeTitle }
        guard let day = store.dailyNoteDay(for: note.id), let date = day.date, !day.isAutomaticTitle(note.title) else { return note.title }
        return "\(date.formatted(Self.dayFormat)) · \(note.title)"
    }

    /// The name of the open folder, tag or other scope while it has no notes.
    var emptyScopeTitle: String? { store.scope == .all ? nil : store.scopeTitle }
    var showsDailyNotes: Bool { store.scope == .daily }

    // MARK: - Writing

    func updateText(_ text: String, of note: Note) { store.updateText(text, for: note.id) }

    func openLink(to file: String, heading: String?) { store.openNoteLink(file, heading: heading) }

    func headingRequest(in note: Note) -> NoteHeadingRequest? {
        store.headingRequest.flatMap { $0.noteID == note.id ? $0 : nil }
    }

    /// Where the insertion point was when the note was last open.
    func savedSelection(in note: Note) -> NSRange? { store.selections[note.id] }
    func saveSelection(_ selection: NSRange, in note: Note) { store.selections[note.id] = selection }

    func outline(for note: Note) -> HeadingOutline { outlines.outline(for: note.id) }

    // MARK: - Finding

    /// Returns whether there is a note to search in.
    func find() -> Bool {
        guard canEdit, let note else { return false }
        finder.open()
        finder.update(source: note.text)
        return true
    }

    /// Finds what was searched for in all notes, after one of them was opened from the results.
    func showRequestedMatches() {
        guard let request = store.findRequest, let note, note.id == request.noteID else { return }
        finder.open(query: request.query)
        finder.update(source: note.text, reset: true)
    }

    func closeFinder() { finder.close(restoreFocus: false) }

    func noteDidChange() {
        if store.findRequest?.noteID != store.selectedID { closeFinder() }
    }

    // MARK: - Tags and status

    /// The note whose tags show below the text. Archived and deleted notes don’t show theirs.
    var noteWithTags: Note? {
        note.flatMap { store.status(for: $0.id) == .active ? $0 : nil }
    }

    func tags(of note: Note) -> [NoteTag] { store.tags(for: note.id) }
    func icon(for tag: NoteTag) -> String { store.tagIcon(for: tag) }

    /// The day of a daily note, as the button that changes it shows it.
    var dayTitle: String? {
        note.flatMap { store.dailyNoteDay(for: $0.id)?.date }?.formatted(Self.dayFormat)
    }

    var canOrganize: Bool { actions.canOrganize && noteWithTags != nil }

    var status: Status? {
        if let error = store.saveError {
            Status(text: "Couldn’t save", icon: "circle-exclamation-point", details: error, retry: .saving)
        } else if let error = store.loadError {
            Status(text: "Some notes couldn’t be opened", icon: "circle-exclamation-point", details: error)
        } else if let error = store.organizationLoadError {
            Status(text: "Couldn’t open note organization", icon: "circle-exclamation-point", details: error)
        } else if let error = store.trashCleanupError {
            Status(text: "Couldn’t remove expired notes", icon: "circle-exclamation-point", details: error, retry: .emptyingTrash)
        } else if canEdit {
            store.isSaving ? Status(text: "Saving…", icon: "ellipsis") : Status(text: "Saved", icon: "check")
        } else {
            nil
        }
    }

    func retry(_ retry: Status.Retry) {
        switch retry {
        case .saving: store.saveNow()
        case .emptyingTrash: store.purgeExpiredTrash()
        }
    }
}
