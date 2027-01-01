import Foundation

/// Keeps the outline of the note on screen, so the editor and the table of contents share it.
@MainActor
final class NoteOutlines {
    private var current: (id: UUID, outline: HeadingOutline)?

    func outline(for id: UUID) -> HeadingOutline {
        if let current, current.id == id { return current.outline }
        let outline = HeadingOutline()
        current = (id, outline)
        return outline
    }
}
