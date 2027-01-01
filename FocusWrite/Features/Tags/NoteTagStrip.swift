import SwiftUI

struct NoteTagStrip: View {
    let tags: [NoteTag]
    let store: NotesStore
    let palette: EditorPalette
    let browse: (NoteTag) -> Void
    let remove: (NoteTag) -> Void
    let add: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(tags) { tag in
                    RemovableTagPill(tag: tag, palette: palette, icon: store.tagIcon(for: tag)) {
                        browse(tag)
                    } remove: {
                        remove(tag)
                    }
                }
                if store.organizationLoadError == nil { addButton }
            }
            .padding(.horizontal, 19)
        }
        .scrollIndicators(.hidden)
        .padding(.top, 5)
        .accessibilityLabel("Note Tags")
    }

    /// Looks like a tag, with a plus where tags have their remove button.
    private var addButton: some View {
        Button(action: add) {
            HStack(spacing: 4) {
                Text(tags.isEmpty ? "Add a tag" : "Add more tags")
                    .font(.caption.weight(.medium))
                Lucide.image("plus", size: 10)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(palette.secondary)
            .background(palette.secondary.opacity(0.13), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
