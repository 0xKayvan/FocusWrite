import SwiftUI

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
