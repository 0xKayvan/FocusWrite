import Foundation
import Observation

/// Adds and removes the tags of a note. Every change is saved right away.
@MainActor
@Observable
final class NoteTagEditorViewModel {
    let note: Note
    private let store: NotesStore

    var input = "" {
        didSet { if input != oldValue { highlighted = nil } }
    }
    /// Chosen with the arrow keys, so Return adds it. Only hovering must not change what Return does.
    private(set) var highlighted: NoteTag?
    private(set) var error: String?
    private var knownTags: [NoteTag] = []

    init(store: NotesStore, note: Note) {
        self.store = store
        self.note = note
    }

    var tags: [NoteTag] { store.tags(for: note.id) }

    /// Existing tags that match what was typed and aren’t on the note yet.
    var suggestions: [NoteTag] {
        let tags = tags
        return NoteTag.suggestions(for: input, in: knownTags.filter { !tags.contains($0) })
    }

    var canAdd: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func icon(for tag: NoteTag) -> String { store.tagIcon(for: tag) }
    func iconColor(for tag: NoteTag) -> SidebarIconColor? { store.iconColor(for: tag) }

    func loadSuggestions() {
        knownTags = store.tagTree.flatMap(\.allTags)
    }

    /// Returns whether there was anything to highlight.
    func moveHighlight(by offset: Int) -> Bool {
        let suggestions = suggestions
        guard !suggestions.isEmpty else { return false }
        guard let highlighted, let index = suggestions.firstIndex(of: highlighted) else {
            highlighted = offset > 0 ? suggestions.first : suggestions.last
            return true
        }
        // Moving past either end goes back to what was typed.
        let next = index + offset
        self.highlighted = suggestions.indices.contains(next) ? suggestions[next] : nil
        return true
    }

    /// Adds the highlighted suggestion, or else what was typed.
    func submit() {
        if let highlighted { add(highlighted) } else { addInput() }
    }

    func add(_ tag: NoteTag) {
        input = tag.path
        addInput()
    }

    func addInput() {
        guard canAdd else { return }
        guard let tag = NoteTag(input) else {
            error = "Enter a tag name for each level."
            return
        }
        if save(tags.contains(tag) ? tags : tags + [tag]) { input = "" }
    }

    func remove(_ tag: NoteTag) {
        save(tags.filter { $0 != tag })
    }

    @discardableResult
    private func save(_ tags: [NoteTag]) -> Bool {
        do {
            try store.setTags(tags, for: note.id)
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
