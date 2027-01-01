import SwiftUI

struct FolderNoteDrop: ViewModifier {
    let store: NotesStore
    let folderID: UUID?
    let palette: EditorPalette
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .dropDestination(for: DraggedNote.self) { notes, _ in
                var moved = false
                for note in notes {
                    if store.moveNote(note.id, to: folderID) { moved = true }
                }
                return moved
            } isTargeted: {
                isTargeted = $0 && store.organizationLoadError == nil
            }
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(palette.accent, lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
    }
}
