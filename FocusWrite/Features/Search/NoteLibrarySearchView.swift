import SwiftUI

struct NoteLibrarySearchView: View {
    let palette: EditorPalette
    let select: (Note, String?) -> Void

    @State private var model: NoteLibrarySearchViewModel
    @FocusState private var focusesQuery: Bool
    @Environment(\.dismiss) private var dismiss

    /// `select` gets the chosen note, and what to look for in it.
    init(store: NotesStore, mode: NoteLibrarySearchMode, palette: EditorPalette, select: @escaping (Note, String?) -> Void) {
        self.palette = palette
        self.select = select
        _model = State(initialValue: NoteLibrarySearchViewModel(store: store, mode: mode))
    }

    var body: some View {
        let results = model.results
        let selectedIndex = model.selectedIndex
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Lucide.image("search").foregroundStyle(palette.secondary)
                TextField(model.mode.rawValue, text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($focusesQuery)
                    .onSubmit {
                        if let result = model.selectedResult { open(result) }
                    }
                    .onKeyPress(.upArrow) { model.moveSelection(by: -1) ? .handled : .ignored }
                    .onKeyPress(.downArrow) { model.moveSelection(by: 1) ? .handled : .ignored }
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            Rectangle().fill(palette.rule).frame(height: 1)
            if results.isEmpty {
                Text(model.emptyMessage)
                    .foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(results) { result in
                                let isSelected = results.indices.contains(selectedIndex) && result.id == results[selectedIndex].id
                                Button {
                                    open(result)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(result.title).font(.body.weight(.medium)).lineLimit(1)
                                        if let excerpt = result.excerpt {
                                            Text(excerpt).font(.subheadline).foregroundStyle(palette.secondary).lineLimit(2)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: isSelected))
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                                .id(result.id)
                            }
                        }
                        .padding(.horizontal, 7)
                        .padding(.bottom, 8)
                    }
                    .onChange(of: selectedIndex) { _, index in
                        if results.indices.contains(index) { proxy.scrollTo(results[index].id) }
                    }
                }
            }
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .accessibilityLabel(model.mode.rawValue)
        #if os(macOS)
        .frame(width: 450, height: 325)
        #endif
        .onAppear { focusesQuery = true }
    }

    private func open(_ result: NoteLibrarySearchMode.Result) {
        select(result.note, model.queryInNote(for: result))
        dismiss()
    }
}
