import SwiftUI

struct NoteWritingSurface: View {
    let source: String
    let imageDirectory: URL
    let preferences: EditorPreferences
    var outline: HeadingOutline?
    var headingRequest: NoteHeadingRequest?
    var openNoteLink: ((String, String?) -> Void)?
    var finder: NoteFindSession?
    /// Lets the text scroll behind the toolbar and other bars around the editor.
    var scrollsUnderBars = false
    /// Where the insertion point starts.
    var savedSelection: NSRange?
    var onSelectionChange: ((NSRange) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?
    let onChange: (String) -> Void

    @State private var slashMenu = SlashCommandMenu()
    @State private var localFinder = NoteFindSession()
    @Environment(\.colorScheme) private var colorScheme

    private var activeFinder: NoteFindSession { finder ?? localFinder }

    var body: some View {
        GeometryReader { geometry in
            let safeArea = scrollsUnderBars ? geometry.safeAreaInsets : EdgeInsets()
            let insets = VerticalInsets(top: safeArea.top, bottom: safeArea.bottom)
            WritingEditor(
                source: source, imageDirectory: imageDirectory,
                font: preferences.font, headingFont: preferences.headingFont, codeFont: preferences.codeFont,
                width: preferences.width, theme: preferences.theme.resolved(for: colorScheme),
                writingDirection: preferences.writingDirection,
                dimsParagraphs: preferences.dimsParagraphs, typewriterMode: preferences.typewriterMode,
                slashMenu: slashMenu, outline: outline, headingRequest: headingRequest, openNoteLink: openNoteLink,
                finder: activeFinder, findMatch: activeFinder.match,
                barInsets: insets, savedSelection: savedSelection, onSelectionChange: onSelectionChange,
                onShortcut: performShortcut, onChange: onChange
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .barFade(preferences.theme.palette.paper, insets: insets)
            .overlay(alignment: .topLeading) {
                if slashMenu.query != nil {
                    SlashCommandPopover(menu: slashMenu, palette: preferences.theme.palette)
                }
            }
            .ignoresSafeArea(.container, edges: scrollsUnderBars ? VerticalInsets.edges : [])
        }
        #if os(iOS)
        .bar(edge: .top) {
            if activeFinder.isPresented { NoteFindBar(finder: activeFinder, palette: preferences.theme.palette) }
        }
        #endif
        .onChange(of: source) { _, _ in
            if activeFinder.isPresented { activeFinder.update(source: source) }
        }
        .onChange(of: activeFinder.query) { _, _ in
            if activeFinder.isPresented { activeFinder.update(source: source, reset: true) }
        }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        switch shortcut {
        case .find:
            slashMenu.dismiss()
            activeFinder.open()
            activeFinder.update(source: source)
        case .findNext, .findPrevious:
            guard activeFinder.isPresented, !activeFinder.query.isEmpty else { return performShortcut(.find) }
            activeFinder.advance(forward: shortcut == .findNext)
        default:
            return onShortcut?(shortcut) ?? false
        }
        return true
    }
}
