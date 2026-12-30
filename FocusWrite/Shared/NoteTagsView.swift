import SwiftUI

struct NoteTagPill: View {
    let tag: NoteTag
    let palette: EditorPalette
    var icon: String? = nil
    var showsFullPath = true

    var body: some View {
        Label {
            Text(showsFullPath ? tag.path : tag.name).lineLimit(1)
        } icon: {
            Lucide.image(Lucide.tagIcon(icon), size: 12)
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

struct NoteTagStrip: View {
    let tags: [NoteTag]
    let store: NotesStore
    let palette: EditorPalette
    let browse: (NoteTag) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(tags) { tag in
                    Button { browse(tag) } label: {
                        NoteTagPill(tag: tag, palette: palette, icon: store.tagIcon(for: tag))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Show notes with this tag")
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, 5)
        .background(palette.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
        .accessibilityLabel("Note Tags")
    }
}

struct NoteTagEditor: View {
    let store: NotesStore
    let note: Note
    let palette: EditorPalette

    @State private var tags: [NoteTag]
    @State private var input = ""
    @State private var error: String?
    @FocusState private var focusesInput: Bool
    @Environment(\.dismiss) private var dismiss

    init(store: NotesStore, note: Note, palette: EditorPalette) {
        self.store = store
        self.note = note
        self.palette = palette
        _tags = State(initialValue: store.tags(for: note.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tags").font(.headline).accessibilityAddTraits(.isHeader)
            Text(note.title)
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
                .lineLimit(1)

            HStack {
                TextField("#work/projects", text: $input)
                    .accessibilityLabel("Tag Name")
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .focused($focusesInput)
                    .onSubmit { _ = addTag() }
                Button("Add") { _ = addTag() }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Text(error ?? "Use / to create nested tags.")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(tags) { tag in
                        HStack {
                            NoteTagPill(tag: tag, palette: palette, icon: store.tagIcon(for: tag))
                            Spacer(minLength: 0)
                            Button {
                                tags.removeAll { $0 == tag }
                            } label: {
                                Lucide.image("x", size: 13)
                                    .frame(width: 30, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(SurfaceButtonStyle(palette: palette))
                            .accessibilityLabel("Remove \(tag.label)")
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done", action: finish)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 400, height: 320)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .background(palette.paper)
        .onAppear { focusesInput = true }
    }

    private func addTag() -> Bool {
        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        guard let tag = NoteTag(input) else {
            error = "Enter a tag name for each level."
            return false
        }
        if !tags.contains(tag) { tags.append(tag) }
        input = ""
        error = nil
        return true
    }

    private func finish() {
        guard addTag() else { return }
        do {
            try store.setTags(tags, for: note.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct TagIconPicker: View {
    let tag: NoteTag
    let selected: String
    let palette: EditorPalette
    let choose: (String) -> Void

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
            Button { select(Lucide.defaultTagIcon) } label: {
                Lucide.label("Use Default", Lucide.defaultTagIcon)
                    .padding(6)
            }
            .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected == Lucide.defaultTagIcon))
            .accessibilityAddTraits(selected == Lucide.defaultTagIcon ? .isSelected : [])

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
        .background(palette.paper)
    }

    private func select(_ icon: String) {
        choose(icon)
        dismiss()
    }
}
