import SwiftUI

struct TagIconPicker: View {
    let tag: NoteTag
    let selected: String?
    let palette: EditorPalette
    let choose: (String?) -> Void

    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    private var results: [String] {
        let words = search.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map { $0.lowercased() }
        guard !words.isEmpty else { return Lucide.names }
        return Lucide.names.filter { name in words.allSatisfy { name.contains($0) } }
    }

    var body: some View {
        let results = results
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Choose Icon for \(tag.label)")
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 8) {
                Lucide.image("search")
                    .foregroundStyle(palette.secondary)
                    .accessibilityHidden(true)
                TextField("Search icons", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
            }
            Button { select(nil) } label: {
                Lucide.label("Automatic", TagIconSuggestions.icon(for: tag))
                    .padding(6)
            }
            .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected == nil))
            .accessibilityAddTraits(selected == nil ? .isSelected : [])

            if results.isEmpty {
                Text("No matching icons")
                    .foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 5)], spacing: 5) {
                        ForEach(results, id: \.self) { name in
                            let title = name.replacingOccurrences(of: "-", with: " ").capitalized
                            Button { select(name) } label: {
                                Lucide.image(name, size: 22)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected == name))
                            .help(title)
                            .accessibilityLabel(title)
                            .accessibilityAddTraits(selected == name ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .padding(18)
        #if os(macOS)
        .frame(width: 440, height: 430)
        #else
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
    }

    private func select(_ icon: String?) {
        choose(icon)
        dismiss()
    }
}
