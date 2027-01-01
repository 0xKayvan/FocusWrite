import SwiftUI

/// A tag of a note with a button that removes it.
struct RemovableTagPill: View {
    let tag: NoteTag
    let palette: EditorPalette
    let icon: String
    var browse: (() -> Void)?
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let browse {
                Button(action: browse) { label }
                    .buttonStyle(.plain)
                    .accessibilityHint("Show notes with this tag")
            } else {
                label
            }
            Button(action: remove) {
                Lucide.image("x", size: 10)
                    .padding(.leading, 4)
                    .padding(.trailing, 7)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove Tag")
            .accessibilityLabel("Remove \(tag.label)")
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(palette.accent)
        .background(palette.accent.opacity(0.13), in: Capsule())
    }

    private var label: some View {
        Label {
            Text(tag.path).lineLimit(1)
        } icon: {
            Lucide.image(icon, size: 12)
        }
        .labelStyle(.titleAndIcon)
        .font(.caption.weight(.medium))
        .padding(.leading, 7)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .accessibilityLabel(tag.label)
        .help(tag.label)
    }
}
