import Foundation

enum NoteLibrarySearchMode: String, Identifiable {
    case allNotes = "Search All Notes"
    case titles = "Open Note by Title"

    var id: Self { self }

    struct Result: Identifiable {
        let note: Note
        let title: String
        let excerpt: String?
        var id: UUID { note.id }
    }

    func results(in notes: [Note], matching query: String) -> [Result] {
        notes.compactMap { note in
            let title = note.title
            let matchesTitle = query.isEmpty || title.localizedStandardContains(query)
            if query.isEmpty || self == .titles {
                return matchesTitle ? Result(note: note, title: title, excerpt: nil) : nil
            }
            let text = note.text as NSString
            let match = text.localizedStandardRange(of: query)
            guard match.location != NSNotFound else {
                return matchesTitle ? Result(note: note, title: title, excerpt: nil) : nil
            }
            let line = text.lineRange(for: match)
            let start = max(line.location, match.location - 55)
            let end = min(NSMaxRange(line), NSMaxRange(match) + 60)
            let range = NSRange(location: start, length: end - start)
            let excerpt = text.substring(with: text.rangeOfComposedCharacterSequences(for: range))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(note: note, title: title, excerpt: excerpt)
        }
    }
}
