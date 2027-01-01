import SwiftUI

struct NoteLibrarySearchView: View {
    let notes: [Note]
    let mode: NoteLibrarySearchMode
    let palette: EditorPalette
    let select: (Note, String?) -> Void

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var focusesQuery: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = mode.results(in: notes, matching: term)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Lucide.image("search").foregroundStyle(palette.secondary)
                TextField(mode.rawValue, text: $query)
                    .textFieldStyle(.plain)
                    .focused($focusesQuery)
                    .onSubmit {
                        if let result = results.indices.contains(selectedIndex) ? results[selectedIndex] : results.first {
                            open(result, term: term)
                        }
                    }
                    .onKeyPress(.upArrow) { moveSelection(by: -1, count: results.count) }
                    .onKeyPress(.downArrow) { moveSelection(by: 1, count: results.count) }
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            Rectangle().fill(palette.rule).frame(height: 1)
            if results.isEmpty {
                Text(notes.isEmpty ? "No notes yet" : "No matching notes")
                    .foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(results) { result in
                                let isSelected = results.indices.contains(selectedIndex) && result.id == results[selectedIndex].id
                                Button {
                                    open(result, term: term)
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
        .accessibilityLabel(mode.rawValue)
        #if os(macOS)
        .frame(width: 450, height: 325)
        #endif
        .onAppear { focusesQuery = true }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
    }

    private func moveSelection(by step: Int, count: Int) -> KeyPress.Result {
        guard count > 0 else { return .ignored }
        selectedIndex = min(max(selectedIndex + step, 0), count - 1)
        return .handled
    }

    private func open(_ result: NoteLibrarySearchMode.Result, term: String) {
        select(result.note, result.excerpt != nil ? term : nil)
        dismiss()
    }
}
