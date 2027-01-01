import SwiftUI

struct FolderNoteDrop: ViewModifier {
    let model: LibraryViewModel
    let folderID: UUID?
    let palette: EditorPalette
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .dropDestination(for: DraggedNote.self) { notes, _ in
                model.move(notes, to: folderID)
            } isTargeted: {
                isTargeted = $0 && model.canOrganize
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
