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

/// A tag of a note with a button that removes it.
private struct RemovableTagPill: View {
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

struct NoteTagEditor: View {
    let store: NotesStore
    let note: Note
    let palette: EditorPalette

    @State private var knownTags: [NoteTag] = []
    @State private var input = ""
    /// Chosen with the arrow keys, so Return adds it. Only hovering must not change what Return does.
    @State private var highlighted: NoteTag?
    @State private var hovered: NoteTag?
    @State private var error: String?
    @FocusState private var focusesInput: Bool
    @Environment(\.dismiss) private var dismiss

    private var tags: [NoteTag] { store.tags(for: note.id) }

    var body: some View {
        let suggestions = NoteTag.suggestions(for: input, in: knownTags.filter { !tags.contains($0) })
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tags").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(note.title)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { dismiss() } label: {
                    Lucide.image("x")
                        #if os(macOS)
                        .frame(width: 28, height: 28)
                        #else
                        .frame(width: 44, height: 44)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette))
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
                .help("Close")
                // Lines the icon up with the edges of the content.
                .padding([.top, .trailing], -8)
            }

            HStack {
                TextField("#work/projects", text: $input)
                    .accessibilityLabel("Tag Name")
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .focused($focusesInput)
                    .onSubmit {
                        if let highlighted { add(highlighted) } else { addTag() }
                    }
                    .onKeyPress(.upArrow) { moveHighlight(by: -1, in: suggestions) }
                    .onKeyPress(.downArrow) { moveHighlight(by: 1, in: suggestions) }
                    .onChange(of: input) { _, _ in highlighted = nil }
                Button("Add") { addTag() }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .overlay {
                if !suggestions.isEmpty {
                    GeometryReader { field in
                        suggestionList(suggestions)
                            .fixedSize(horizontal: false, vertical: true)
                            .offset(y: field.size.height + 6)
                    }
                }
            }
            .zIndex(1)
            Text(error ?? "Use / to create nested tags.")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(tags) { tag in
                        RemovableTagPill(tag: tag, palette: palette, icon: store.tagIcon(for: tag)) {
                            save(tags.filter { $0 != tag })
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 400, height: 320)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .onAppear {
            knownTags = store.tagTree.flatMap(\.allTags)
            focusesInput = true
        }
    }

    private func suggestionList(_ suggestions: [NoteTag]) -> some View {
        VStack(spacing: 0) {
            ForEach(suggestions) { tag in
                Button { add(tag) } label: {
                    HStack(spacing: 8) {
                        Lucide.image(store.tagIcon(for: tag), size: 13)
                            .foregroundStyle(store.iconColor(for: tag).map { Color(palette.iconColor($0)) } ?? palette.secondary)
                        Text(tag.path).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    #if os(macOS)
                    .frame(height: 26)
                    #else
                    .frame(height: 40)
                    #endif
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: highlighted == tag || hovered == tag))
                .onHover { if $0 { hovered = tag } else if hovered == tag { hovered = nil } }
                .accessibilityLabel("Add \(tag.label)")
                .accessibilityAddTraits(highlighted == tag ? .isSelected : [])
            }
        }
        .padding(5)
        .floatingSurface(palette)
    }

    private func moveHighlight(by offset: Int, in suggestions: [NoteTag]) -> KeyPress.Result {
        guard !suggestions.isEmpty else { return .ignored }
        guard let highlighted, let index = suggestions.firstIndex(of: highlighted) else {
            highlighted = offset > 0 ? suggestions.first : suggestions.last
            return .handled
        }
        // Moving past either end goes back to what was typed.
        let next = index + offset
        self.highlighted = suggestions.indices.contains(next) ? suggestions[next] : nil
        return .handled
    }

    private func add(_ tag: NoteTag) {
        input = tag.path
        addTag()
        highlighted = nil
        focusesInput = true
    }

    private func addTag() {
        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let tag = NoteTag(input) else {
            error = "Enter a tag name for each level."
            return
        }
        if save(tags.contains(tag) ? tags : tags + [tag]) { input = "" }
    }

    @discardableResult
    private func save(_ tags: [NoteTag]) -> Bool {
        do {
            try store.setTags(tags, for: note.id)
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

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
