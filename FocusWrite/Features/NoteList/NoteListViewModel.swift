import Foundation
import Observation

/// The notes of the folder, tag or other scope that is open in the library.
@MainActor
@Observable
final class NoteListViewModel {
    /// What a row shows.
    struct Row {
        enum DateLabel: Equatable {
            case deletes(Date)
            case relative(String)
            case day(Date)
            case edited(Date)
        }

        struct Tag: Identifiable {
            let tag: NoteTag
            let icon: String
            var id: NoteTag { tag }
        }

        let title: String
        let isSelected: Bool
        /// Whether the list shows daily notes only, which then lead with their day.
        let isInDailyNotes: Bool
        let date: DateLabel
        /// The day of a daily note among other notes.
        let dailyDate: Date?
        /// The day beside the title in a compact list of daily notes.
        let dayLabel: String?
        let folderPath: String?
        let tags: [Tag]
        let hiddenTagCount: Int
        let canDrag: Bool
    }

    /// The button beside the list options.
    enum PrimaryAction {
        case newNote, openTodaysNote, emptyTrash
    }

    private static let shownTagCount = 2

    let actions: NoteActions
    private var store: NotesStore { actions.store }
    private var preferences: EditorPreferences { actions.preferences }

    init(actions: NoteActions) {
        self.actions = actions
    }

    var title: String { store.scopeTitle }
    var scope: NoteScope { store.scope }
    var selectedID: UUID? { store.selectedID }
    var isCompact: Bool { preferences.compactNoteList }
    var canSort: Bool { scope != .daily }

    var notes: [Note] { store.visibleNotes(sortedBy: preferences.noteListSort) }

    var emptyMessage: String {
        switch scope {
        case .daily: "No daily notes"
        case .archive: "No archived notes"
        case .trash: "Trash is empty"
        default: "No notes"
        }
    }

    var primaryAction: PrimaryAction {
        switch scope {
        case .trash: .emptyTrash
        case .daily: .openTodaysNote
        default: .newNote
        }
    }

    var canEmptyTrash: Bool { !store.visibleNotes.isEmpty }

    func emptyTrash() {
        actions.removal = .emptyTrash(store.visibleNotes.map(\.id))
    }

    // MARK: - Sections

    /// The month above the note at `index`, if it’s the first daily note of that month.
    func monthHeader(at index: Int, in notes: [Note]) -> String? {
        guard let month = month(of: notes[index]), index == 0 || self.month(of: notes[index - 1]) != month else { return nil }
        return month
    }

    func isLastInSection(at index: Int, in notes: [Note]) -> Bool {
        index + 1 >= notes.count || month(of: notes[index + 1]) != month(of: notes[index])
    }

    /// The selected note has a background, which replaces the lines around it.
    func showsDivider(below index: Int, in notes: [Note]) -> Bool {
        !isLastInSection(at: index, in: notes) && notes[index].id != selectedID && notes[index + 1].id != selectedID
    }

    private func month(of note: Note) -> String? {
        scope == .daily ? store.dailyNoteDay(for: note.id)?.monthTitle : nil
    }

    // MARK: - Rows

    /// Made for the rows on screen only, because finding titles takes a while in long lists.
    func row(for note: Note) -> Row {
        let status = store.status(for: note.id)
        let tags = status == .active ? store.tags(for: note.id) : []
        let isInDailyNotes = scope == .daily
        let folderPath: String? = if case .folder = scope { nil } else { store.folderPath(forNote: note.id) }
        return Row(
            title: note.title,
            isSelected: note.id == selectedID,
            isInDailyNotes: isInDailyNotes,
            date: dateLabel(for: note),
            dailyDate: isInDailyNotes ? nil : store.dailyNoteDay(for: note.id)?.date,
            dayLabel: isInDailyNotes && isCompact ? compactDayLabel(for: note) : nil,
            folderPath: folderPath,
            tags: tags.prefix(Self.shownTagCount).map { .init(tag: $0, icon: store.tagIcon(for: $0)) },
            hiddenTagCount: max(0, tags.count - Self.shownTagCount),
            canDrag: status == .active && actions.canOrganize
        )
    }

    private func dateLabel(for note: Note) -> Row.DateLabel {
        if let expiration = store.trashExpirationDate(for: note.id) { return .deletes(expiration) }
        if scope == .daily, let day = store.dailyNoteDay(for: note.id), let date = day.date {
            return day.relativeTitle(to: actions.today).map { .relative($0) } ?? .day(date)
        }
        return .edited(note.modified)
    }

    private func compactDayLabel(for note: Note) -> String? {
        guard let day = store.dailyNoteDay(for: note.id) else { return nil }
        if let relative = day.relativeTitle(to: actions.today) { return relative }
        return day.isAutomaticTitle(note.title) ? nil : day.date?.formatted(.dateTime.month(.abbreviated).day())
    }
}
