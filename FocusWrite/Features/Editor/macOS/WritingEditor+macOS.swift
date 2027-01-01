#if os(macOS)
import AppKit
import SwiftUI

struct WritingEditor: NSViewRepresentable {
    let source: String
    let imageDirectory: URL
    let font: NSFont
    let headingFont: NSFont
    let codeFont: NSFont
    let width: WritingWidth
    let theme: EditorTheme
    var writingDirection: WritingDirection = .automatic
    let dimsParagraphs: Bool
    let typewriterMode: Bool
    let slashMenu: SlashCommandMenu
    var outline: HeadingOutline?
    var headingRequest: NoteHeadingRequest?
    var openNoteLink: ((String, String?) -> Void)?
    var finder: NoteFindSession?
    var findMatch: NSRange?
    var barInsets = VerticalInsets()
    /// Only applies when the editor appears.
    var savedSelection: NSRange?
    var onSelectionChange: ((NSRange) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?
    let onChange: (String) -> Void

    func makeNSView(context: Context) -> WritingScrollView {
        let view = WritingScrollView()
        view.finder = finder
        view.markdownLayout.images.directory = imageDirectory
        view.markdownLayout.outline = outline
        outline?.jumpToHeading = { [weak view] location in view?.jumpToHeading(at: location) }
        view.editor.slashMenu = slashMenu
        slashMenu.perform = { [weak editor = view.editor] command, range in
            editor?.insert(command, replacing: range)
        }
        view.editor.string = source
        if let savedSelection {
            view.editor.setSelectedRange(savedSelection.clamped(toLength: source.utf16.count))
        } else if Note.startsAtEnd(source) {
            view.editor.setSelectedRange(NSRange(location: source.utf16.count, length: 0))
        }
        view.onChange = onChange
        view.onSelectionChange = onSelectionChange
        view.openNoteLink = openNoteLink
        configure(view)
        finder?.returnFocus = { [weak view] in view?.focusWhenReady() }
        view.onShortcut = onShortcut
        view.revealSearchMatch(findMatch)
        view.followHeadingRequest(headingRequest)
        if finder?.isPresented != true { view.focusWhenReady() }
        return view
    }

    func updateNSView(_ view: WritingScrollView, context: Context) {
        view.markdownLayout.images.directory = imageDirectory
        view.onChange = onChange
        view.onSelectionChange = onSelectionChange
        view.onShortcut = onShortcut
        view.openNoteLink = openNoteLink
        view.updateSource(source)
        configure(view)
        view.revealSearchMatch(findMatch)
        view.followHeadingRequest(headingRequest)
    }

    private func configure(_ view: WritingScrollView) {
        view.barInsets = barInsets
        view.configure(font: font, headingFont: headingFont, codeFont: codeFont, width: width, theme: theme,
                       dimsParagraphs: dimsParagraphs, typewriterMode: typewriterMode, writingDirection: writingDirection)
    }
}
#endif
