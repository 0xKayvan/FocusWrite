import SwiftUI

@MainActor
@Observable
final class NoteFindSession {
    private(set) var isPresented = false
    private(set) var focusRequest = UUID()
    var query = ""
    private(set) var matches: [NSRange] = []
    private(set) var index = 0
    @ObservationIgnored var returnFocus: (() -> Void)?

    var match: NSRange? { isPresented && matches.indices.contains(index) ? matches[index] : nil }

    func open(query: String? = nil) {
        if let query { self.query = query }
        isPresented = true
        focusRequest = UUID()
    }

    func update(source: String, reset: Bool = false) {
        let previous = reset ? nil : match?.location
        let text = source as NSString
        var found: [NSRange] = []
        var start = 0
        while !query.isEmpty, start < text.length {
            let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                                   range: NSRange(location: start, length: text.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            found.append(range)
            start = NSMaxRange(range)
        }
        matches = found
        index = previous.flatMap { location in found.firstIndex { $0.location >= location } } ?? 0
    }

    func advance(forward: Bool) {
        guard !matches.isEmpty else { return }
        index = (index + (forward ? 1 : matches.count - 1)) % matches.count
    }

    func close(restoreFocus: Bool = true) {
        isPresented = false
        guard restoreFocus else { return }
        let request = focusRequest
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPresented, self.focusRequest == request else { return }
            self.returnFocus?()
        }
    }
}

struct NoteFindBar: View {
    enum Size {
        /// Just the query. Return still goes to the next match.
        case small
        case medium
        case full

        var width: CGFloat {
            switch self {
            case .small: 120
            case .medium: 190
            case .full: 250
            }
        }
    }

    @Bindable var finder: NoteFindSession
    let palette: EditorPalette
    var size = Size.full
    #if os(iOS)
    @FocusState private var focusesQuery: Bool
    #endif

    var body: some View {
        HStack(spacing: 5) {
            #if os(macOS)
            MacNoteFindField(finder: finder, query: finder.query, focusRequest: finder.focusRequest, palette: palette)
                .frame(maxWidth: .infinity)
            #else
            Lucide.image("search").foregroundStyle(palette.secondary)
            TextField("Find in Note", text: $finder.query)
                .textFieldStyle(.plain)
                .focused($focusesQuery)
                .onSubmit { finder.advance(forward: true) }
                .task(id: finder.focusRequest) {
                    await Task.yield()
                    guard !Task.isCancelled, finder.isPresented else { return }
                    focusesQuery = true
                }
            #endif
            if size == .full, !finder.query.isEmpty {
                Text(finder.matches.isEmpty ? "No matches" : "\(finder.index + 1) of \(finder.matches.count)")
                    .monospacedDigit()
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            if size != .small {
                button("Previous Match", icon: "chevron-up") { finder.advance(forward: false) }
                    .keyboardShortcut(WritingShortcut.findPrevious.keyboardShortcut)
                    .disabled(finder.matches.isEmpty)
                button("Next Match", icon: "chevron-down") { finder.advance(forward: true) }
                    .keyboardShortcut(WritingShortcut.findNext.keyboardShortcut)
                    .disabled(finder.matches.isEmpty)
            }
            button("Close Find", icon: "x") { finder.close() }
                .keyboardShortcut(.cancelAction)
        }
        .font(.subheadline)
        #if os(macOS)
        .padding(.leading, 4)
        #else
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        #endif
        .foregroundStyle(palette.ink)
    }

    private func button(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Lucide.image(icon)
                .frame(width: 29, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette))
        .accessibilityLabel(title)
        .help(title)
    }
}

enum NoteLibrarySearchMode: String, Identifiable {
    case allNotes = "Search All Notes"
    case titles = "Open Note by Title"

    var id: Self { self }

    struct Result: Identifiable {
        let note: Note
        let title: String
        let excerpt: String?
        var id: UUID { note.id }
    }

    func results(in notes: [Note], matching query: String) -> [Result] {
        notes.compactMap { note in
            let title = note.title
            let matchesTitle = query.isEmpty || title.localizedStandardContains(query)
            if query.isEmpty || self == .titles {
                return matchesTitle ? Result(note: note, title: title, excerpt: nil) : nil
            }
            let text = note.text as NSString
            let match = text.localizedStandardRange(of: query)
            guard match.location != NSNotFound else {
                return matchesTitle ? Result(note: note, title: title, excerpt: nil) : nil
            }
            let line = text.lineRange(for: match)
            let start = max(line.location, match.location - 55)
            let end = min(NSMaxRange(line), NSMaxRange(match) + 60)
            let range = NSRange(location: start, length: end - start)
            let excerpt = text.substring(with: text.rangeOfComposedCharacterSequences(for: range))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(note: note, title: title, excerpt: excerpt)
        }
    }
}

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
