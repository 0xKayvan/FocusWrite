import Foundation
import Observation

/// Finds notes by their text or title.
@MainActor
@Observable
final class NoteLibrarySearchViewModel {
    let mode: NoteLibrarySearchMode
    private let store: NotesStore

    var query = "" {
        didSet { if query != oldValue { selectedIndex = 0 } }
    }
    private(set) var selectedIndex = 0

    init(store: NotesStore, mode: NoteLibrarySearchMode) {
        self.store = store
        self.mode = mode
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Searches every note, so read it once per update.
    var results: [NoteLibrarySearchMode.Result] { mode.results(in: store.activeNotes, matching: term) }

    var emptyMessage: String { store.activeNotes.isEmpty ? "No notes yet" : "No matching notes" }

    /// Returns whether there was anything to select.
    func moveSelection(by step: Int) -> Bool {
        let count = results.count
        guard count > 0 else { return false }
        selectedIndex = min(max(selectedIndex + step, 0), count - 1)
        return true
    }

    /// The result that Return opens.
    var selectedResult: NoteLibrarySearchMode.Result? {
        let results = results
        return results.indices.contains(selectedIndex) ? results[selectedIndex] : results.first
    }

    /// What to look for in the note after opening `result`, or `nil` if only its title matched.
    func queryInNote(for result: NoteLibrarySearchMode.Result) -> String? {
        result.excerpt != nil ? term : nil
    }
}
