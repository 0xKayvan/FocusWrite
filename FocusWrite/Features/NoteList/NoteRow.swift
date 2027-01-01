import SwiftUI

struct NoteRow: View {
    static let spacing: CGFloat = 3
    static let dividerWidth: CGFloat = 1

    let note: Note
    let model: NoteListViewModel
    let palette: EditorPalette
    let openMiniEditor: ((UUID) -> Void)?

    var body: some View {
        let row = model.row(for: note)
        let button = Button(action: open) {
            label(row)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, model.isCompact ? 5 : 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: row.isSelected,
                                       highlightVerticalOutset: Self.spacing + Self.dividerWidth))
        .accessibilityAddTraits(row.isSelected ? .isSelected : [])
        .contextMenu {
            NoteMenu(note: note, actions: model.actions, openMiniEditor: openMiniEditor)
                .labelStyle(.titleAndIcon)
        }
        if row.canDrag {
            button.draggable(DraggedNote(id: note.id))
        } else {
            button
        }
    }

    private func open() {
        #if os(macOS)
        if let openMiniEditor, model.actions.store.editableNote(note.id) != nil, let event = NSApp.currentEvent,
           event.type == .leftMouseUp, event.clickCount == 2 {
            openMiniEditor(note.id)
            return
        }
        #endif
        model.actions.open(note)
    }

    private func label(_ row: NoteListViewModel.Row) -> some View {
        let isCompact = model.isCompact
        return HStack(alignment: .top, spacing: 9) {
            if !isCompact {
                Lucide.image(row.isInDailyNotes ? "calendar-days" : "file-text")
                    .foregroundStyle(row.isSelected ? palette.accent : palette.secondary)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                titleLine(row)
                if !isCompact {
                    dateText(row.date)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondary)
                    if let dailyDate = row.dailyDate {
                        detail("calendar-days") {
                            Text("Daily Note · \(dailyDate, format: .dateTime.month(.abbreviated).day().year())").lineLimit(1)
                        }
                    }
                }
                if let folderPath = row.folderPath {
                    detail("folder") { Text(folderPath).lineLimit(1).truncationMode(.head) }
                        .help(folderPath)
                        .accessibilityLabel("Folder \(folderPath)")
                }
                if !isCompact, !row.tags.isEmpty { tags(row) }
            }
        }
    }

    private func titleLine(_ row: NoteListViewModel.Row) -> some View {
        HStack(spacing: 6) {
            Text(row.title)
                .font(.system(size: 13, weight: row.isSelected ? .semibold : .regular))
                .lineLimit(1)
            if model.isCompact, let dayLabel = row.dayLabel {
                Spacer(minLength: 0)
                Text(dayLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                    .fixedSize()
            }
            if model.isCompact, let dailyDate = row.dailyDate {
                let label = "Daily Note, \(dailyDate.formatted(.dateTime.month(.abbreviated).day().year()))"
                Spacer(minLength: 0)
                Lucide.image("calendar-days", size: 12)
                    .foregroundStyle(palette.secondary)
                    .help(label)
                    .accessibilityLabel(label)
            }
        }
    }

    private func detail(_ icon: String, @ViewBuilder title: () -> some View) -> some View {
        Label(title: title) { Lucide.image(icon, size: 12) }
            .font(.system(size: 11))
            .foregroundStyle(palette.secondary)
    }

    private func dateText(_ date: NoteListViewModel.Row.DateLabel) -> Text {
        switch date {
        case .deletes(let date): Text("Deletes \(date, format: .dateTime.month(.abbreviated).day())")
        case .relative(let title): Text(title)
        case .day(let date): Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .edited(let date): Text(date, format: .dateTime.month(.abbreviated).day().year())
        }
    }

    private func tags(_ row: NoteListViewModel.Row) -> some View {
        HStack(spacing: 4) {
            ForEach(row.tags) { tag in
                NoteTagPill(tag: tag.tag, palette: palette, icon: tag.icon, showsFullPath: false)
            }
            if row.hiddenTagCount > 0 {
                Text("+\(row.hiddenTagCount)")
                    .font(.caption2)
                    .foregroundStyle(palette.secondary)
                    .fixedSize()
                    .accessibilityLabel("\(row.hiddenTagCount) more tags")
            }
        }
    }
}
