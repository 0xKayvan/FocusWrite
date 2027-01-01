import SwiftUI

struct NoteTagPill: View {
    let tag: NoteTag
    let palette: EditorPalette
    let icon: String
    var showsFullPath = true

    var body: some View {
        Label {
            Text(showsFullPath ? tag.path : tag.name).lineLimit(1)
        } icon: {
            Lucide.image(icon, size: 12)
        }
        .labelStyle(.titleAndIcon)
        .font(.caption.weight(.medium))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(palette.accent)
        .background(palette.accent.opacity(0.13), in: Capsule())
        .accessibilityLabel(tag.label)
        .help(tag.label)
    }
}
