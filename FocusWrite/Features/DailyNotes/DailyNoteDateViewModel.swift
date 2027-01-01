import Foundation
import Observation

/// Moves a daily note to another day.
@MainActor
@Observable
final class DailyNoteDateViewModel {
    let note: Note
    private let store: NotesStore
    private let original: DailyNoteDay
    private let takenDays: Set<DailyNoteDay>

    private(set) var day: DailyNoteDay
    private(set) var month: DailyNoteMonth
    private var error: String?

    init(store: NotesStore, note: Note) {
        self.store = store
        self.note = note
        original = store.dailyNoteDay(for: note.id) ?? DailyNoteDay()
        takenDays = store.dailyNoteDays(excluding: note.id)
        day = original
        month = DailyNoteMonth(containing: original)
    }

    var message: String { error ?? day.title(in: .systemWeekday) }
    var hasChanged: Bool { day != original }
    var isTodayTaken: Bool { isTaken(DailyNoteDay()) }

    /// Whether another note has this day.
    func isTaken(_ day: DailyNoteDay) -> Bool { takenDays.contains(day) }

    func showMonth(offset: Int) {
        month = month.adding(offset)
    }

    func select(_ day: DailyNoteDay) {
        self.day = day
        month = DailyNoteMonth(containing: day)
        error = nil
    }

    /// Moves in steps of `offset`, passing over days that already have a note.
    func moveSelection(by offset: Int) {
        var next = day.adding(days: offset)
        while takenDays.contains(next) { next = next.adding(days: offset) }
        select(next)
    }

    /// Returns whether the note moved to the selected day.
    func save() -> Bool {
        do {
            try store.changeDailyNoteDay(of: note.id, to: day)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
