import SwiftUI

struct NoteListView: View {
    let model: NoteListViewModel
    let palette: EditorPalette
    let openMiniEditor: ((UUID) -> Void)?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: NoteRow.spacing) {
                    let notes = model.notes
                    if notes.isEmpty {
                        Text(model.emptyMessage)
                            .font(.subheadline)
                            .foregroundStyle(palette.secondary)
                            .padding(8)
                    }
                    ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                        if let month = model.monthHeader(at: index, in: notes) {
                            Text(month)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(palette.secondary)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 10)
                                .frame(minHeight: 24)
                                .accessibilityAddTraits(.isHeader)
                        }
                        NoteRow(note: note, model: model, palette: palette, openMiniEditor: openMiniEditor)
                            .padding(.bottom, model.isLastInSection(at: index, in: notes) ? 0 : NoteRow.spacing + NoteRow.dividerWidth)
                            .background(alignment: .bottom) {
                                if model.showsDivider(below: index, in: notes) {
                                    Rectangle().fill(palette.rule)
                                        .frame(height: NoteRow.dividerWidth)
                                        .padding(.horizontal, 8)
                                }
                            }
                            .id(note.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .onChange(of: model.selectedID, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: model.scope) { _, _ in
                if let id = model.selectedID { proxy.scrollTo(id) }
            }
        }
    }
}
