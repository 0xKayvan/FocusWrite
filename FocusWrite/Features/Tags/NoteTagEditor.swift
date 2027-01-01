import SwiftUI

struct NoteTagEditor: View {
    let palette: EditorPalette

    @State private var model: NoteTagEditorViewModel
    @State private var hovered: NoteTag?
    @FocusState private var focusesInput: Bool
    @Environment(\.dismiss) private var dismiss

    init(store: NotesStore, note: Note, palette: EditorPalette) {
        self.palette = palette
        _model = State(initialValue: NoteTagEditorViewModel(store: store, note: note))
    }

    var body: some View {
        let suggestions = model.suggestions
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tags").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(model.note.title)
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
                TextField("#work/projects", text: $model.input)
                    .accessibilityLabel("Tag Name")
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .focused($focusesInput)
                    .onSubmit(submit)
                    .onKeyPress(.upArrow) { model.moveHighlight(by: -1) ? .handled : .ignored }
                    .onKeyPress(.downArrow) { model.moveHighlight(by: 1) ? .handled : .ignored }
                Button("Add", action: model.addInput)
                    .disabled(!model.canAdd)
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
            Text(model.error ?? "Use / to create nested tags.")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(model.tags) { tag in
                        RemovableTagPill(tag: tag, palette: palette, icon: model.icon(for: tag)) {
                            model.remove(tag)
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
            model.loadSuggestions()
            focusesInput = true
        }
    }

    private func suggestionList(_ suggestions: [NoteTag]) -> some View {
        VStack(spacing: 0) {
            ForEach(suggestions) { tag in
                Button { add(tag) } label: {
                    HStack(spacing: 8) {
                        Lucide.image(model.icon(for: tag), size: 13)
                            .foregroundStyle(model.iconColor(for: tag).map { Color(palette.iconColor($0)) } ?? palette.secondary)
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
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: model.highlighted == tag || hovered == tag))
                .onHover { if $0 { hovered = tag } else if hovered == tag { hovered = nil } }
                .accessibilityLabel("Add \(tag.label)")
                .accessibilityAddTraits(model.highlighted == tag ? .isSelected : [])
            }
        }
        .padding(5)
        .floatingSurface(palette)
    }

    private func submit() {
        let addsSuggestion = model.highlighted != nil
        model.submit()
        if addsSuggestion { focusesInput = true }
    }

    private func add(_ tag: NoteTag) {
        model.add(tag)
        focusesInput = true
    }
}
