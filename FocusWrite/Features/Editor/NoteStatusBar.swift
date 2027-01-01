import SwiftUI

/// Whether the note is saved, and its day, tags and statistics.
struct NoteStatusBar: View {
    let model: NoteEditorViewModel
    let palette: EditorPalette

    var body: some View {
        HStack(spacing: 6) {
            if let status = model.status { label(for: status) }

            Spacer()

            if model.canEdit, let note = model.note {
                if let title = model.dayTitle {
                    dayButton(title, note: note)
                }
                if model.canOrganize {
                    Button {
                        model.actions.editTags(of: note)
                    } label: {
                        Lucide.image("tag", size: 13)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .help("Edit Tags")
                    .accessibilityLabel("Edit Tags")
                }
                NoteStatisticsButton(note: note, palette: palette)
                    .id(note.id)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(palette.secondary)
        .padding(.horizontal, 19)
        .frame(height: 32)
    }

    @ViewBuilder private func label(for status: NoteEditorViewModel.Status) -> some View {
        if let details = status.details {
            Lucide.label(status.text, status.icon, size: 13)
                .help(details)
        } else {
            Lucide.label(status.text, status.icon, size: 13)
        }
        if let retry = status.retry {
            Button("Retry") { model.retry(retry) }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accent)
        }
    }

    private func dayButton(_ title: String, note: Note) -> some View {
        Button {
            model.actions.changeDate(of: note)
        } label: {
            Label {
                Text(title)
                    .lineLimit(1)
            } icon: {
                Lucide.image("calendar-days", size: 13)
            }
            .padding(.horizontal, 6)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette))
        .disabled(!model.canOrganize)
        .help("Change Date")
        .accessibilityHint("Changes the date of this daily note")
    }
}
