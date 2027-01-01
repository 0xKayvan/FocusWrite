#if os(iOS)
import SwiftUI
import UIKit

struct WritingEditor: UIViewRepresentable {
    let source: String
    let imageDirectory: URL
    let font: UIFont
    let headingFont: UIFont
    let codeFont: UIFont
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

    func makeUIView(context: Context) -> MobileWritingView {
        let view = MobileWritingView()
        view.markdownLayout.outline = outline
        outline?.jumpToHeading = { [weak view] location in view?.jumpToHeading(at: location) }
        view.slashMenu = slashMenu
        finder?.returnFocus = { [weak view] in view?.becomeFirstResponder() }
        slashMenu.perform = { [weak view] command, range in view?.insert(command, replacing: range) }
        updateUIView(view, context: context)
        // A search result selects its match instead.
        if let savedSelection, findMatch == nil {
            view.selectedRange = savedSelection.clamped(toLength: source.utf16.count)
        } else if Note.startsAtEnd(source) {
            view.selectedRange = NSRange(location: source.utf16.count, length: 0)
        }
        view.onSelectionChange = onSelectionChange
        return view
    }

    func updateUIView(_ view: MobileWritingView, context: Context) {
        view.markdownLayout.images.directory = imageDirectory
        view.onChange = onChange
        view.onShortcut = onShortcut
        view.openNoteLink = openNoteLink
        view.barInsets = barInsets
        view.updateSource(source)
        view.configure(font: font, headingFont: headingFont, codeFont: codeFont, width: width, theme: theme,
                       dimsParagraphs: dimsParagraphs, typewriterMode: typewriterMode, writingDirection: writingDirection)
        view.revealSearchMatch(findMatch)
        view.followHeadingRequest(headingRequest)
    }
}
#endif
