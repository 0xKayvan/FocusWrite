#if os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers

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

final class MobileWritingView: UITextView, UITextViewDelegate, UITextPasteDelegate, UITextDropDelegate {
    var onChange: ((String) -> Void)?
    var onSelectionChange: ((NSRange) -> Void)?
    var openNoteLink: ((String, String?) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?
    private var lastHeadingRequest: UUID?
    private var headingJumpPending = false

    /// Only the top bar covers the text on iOS.
    var barInsets = VerticalInsets() {
        didSet {
            guard barInsets.top != oldValue.top else { return }
            let y = contentOffset.y + oldValue.top
            contentInset.top = barInsets.top
            verticalScrollIndicatorInsets.top = barInsets.top
            setContentOffset(CGPoint(x: 0, y: y - barInsets.top), animated: false)
            setNeedsLayout()
        }
    }

    private var uncoveredMinY: CGFloat { contentOffset.y + barInsets.top }
    private var uncoveredHeight: CGFloat { max(0, bounds.height - barInsets.top) }
    var slashMenu: SlashCommandMenu?

    private let placeholder = UILabel()
    private let gutter = EditorGutterView()
    fileprivate let markdownLayout: MarkdownLayoutManager
    private var theme = EditorTheme.system
    private var appliedFonts: EditorFonts?
    private var appliedFont: UIFont? { appliedFonts?.body }
    private var writingWidth = WritingWidth.medium
    private var writingDirection = WritingDirection.automatic
    private var dimsParagraphs = false
    private var typewriterMode = false
    private var scrollScheduled = false
    private var textScrollOffsetOnExit: CGFloat?
    private var preservedScrollAnchor: MarkdownLayoutManager.ViewportAnchor?
    private let caretScrollAnimator = TypewriterScrollAnimator()
    private var rendering = false

    init() {
        let layout = MarkdownLayoutManager()
        markdownLayout = layout
        let storage = NSTextStorage()
        let container = NSTextContainer(size: .zero)
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        super.init(frame: .zero, textContainer: container)

        delegate = self
        pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [
            UTType.plainText.identifier, UTType.image.identifier, UTType.fileURL.identifier
        ])
        pasteDelegate = self
        textDropDelegate = self
        backgroundColor = .clear
        contentInsetAdjustmentBehavior = .never
        alwaysBounceVertical = true
        keyboardDismissMode = .onDrag
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        autocorrectionType = .no
        autocapitalizationType = .none
        spellCheckingType = .no
        accessibilityLabel = "Note editor"

        placeholder.text = "Start writing in Markdown…"
        placeholder.isAccessibilityElement = false
        addSubview(placeholder)

        gutter.editor = self
        gutter.backgroundColor = .clear
        gutter.isOpaque = false
        gutter.onToggle = { [weak self] id in self?.toggleHeadingFold(id) }
        gutter.onToggleCheckbox = { [weak self] edit in self?.toggleCheckbox(edit) }
        addSubview(gutter)
        caretScrollAnimator.onScroll = { [weak self] y in
            self?.setContentOffset(CGPoint(x: 0, y: y), animated: false)
        }
        markdownLayout.images.onChange = { [weak self] in
            guard let self else { return }
            self.renderMarkdown(force: true)
            self.scheduleCaretScroll()
        }
        markdownLayout.diagrams.onChange = { [weak self] in
            guard let self else { return }
            let y = self.uncoveredMinY - self.textContainerInset.top
            self.preservedScrollAnchor = self.preservedScrollAnchor ?? self.markdownLayout.viewportAnchor(at: y)
            self.renderMarkdown(force: true)
            self.scheduleCaretScroll()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func configure(
        font: UIFont, headingFont: UIFont? = nil, codeFont: UIFont? = nil,
        width: WritingWidth, theme: EditorTheme, dimsParagraphs: Bool, typewriterMode: Bool,
        writingDirection: WritingDirection = .automatic
    ) {
        let fonts = EditorFonts(body: font, heading: headingFont, code: codeFont)
        let fontChanged = appliedFonts != fonts
        let themeChanged = self.theme != theme
        let directionChanged = self.writingDirection != writingDirection
        let modeChanged = self.typewriterMode != typewriterMode
        let layoutChanged = fontChanged || writingWidth != width || modeChanged || directionChanged
        let focusChanged = self.dimsParagraphs != dimsParagraphs
        if modeChanged {
            textScrollOffsetOnExit = typewriterMode ? nil : uncoveredMinY - textContainerInset.top
        }
        writingWidth = width
        self.writingDirection = writingDirection
        self.theme = theme
        self.dimsParagraphs = dimsParagraphs
        self.typewriterMode = typewriterMode
        appliedFonts = fonts

        if fontChanged {
            self.font = font
            placeholder.font = font
        }
        if fontChanged || themeChanged {
            tintColor = theme.palette.accentColor
            placeholder.textColor = theme.palette.secondaryColor
        }
        if fontChanged || themeChanged || focusChanged || directionChanged {
            renderMarkdown(force: fontChanged || themeChanged)
        }
        if layoutChanged {
            caretScrollAnimator.stop()
            setNeedsLayout()
            scheduleCaretScroll()
        }
    }

    func updateSource(_ source: String) {
        guard text != source else { return }
        preservedScrollAnchor = nil
        let caret = selectedRange.location
        let location = caret == text.utf16.count ? source.utf16.count : min(caret, source.utf16.count)
        text = source
        undoManager?.removeAllActions()
        selectedRange = NSRange(location: location, length: 0)
        placeholder.isHidden = !source.isEmpty
        renderMarkdown()
    }

    func jumpToHeading(at location: Int) {
        guard location < text.utf16.count, markedTextRange == nil else { return }
        preservedScrollAnchor = nil
        headingJumpPending = true
        selectedRange = NSRange(location: location, length: 0)
        renderMarkdown()
        scheduleCaretScroll()
    }

    func revealSearchMatch(_ match: NSRange?) {
        guard markdownLayout.setSearchMatch(match), let match, NSMaxRange(match) <= text.utf16.count else { return }
        preservedScrollAnchor = nil
        headingJumpPending = true
        selectedRange = match
        renderMarkdown()
        scheduleCaretScroll()
    }

    func followHeadingRequest(_ request: NoteHeadingRequest?) {
        guard let request, lastHeadingRequest != request.id else { return }
        lastHeadingRequest = request.id
        DispatchQueue.main.async { [weak self] in
            guard let self, self.lastHeadingRequest == request.id else { return }
            self.follow(.note(file: nil, heading: request.heading))
        }
    }

    private func follow(_ link: MarkdownLink) {
        switch link {
        case .external(let url): UIApplication.shared.open(url)
        case .note(let file, let heading):
            if let file { openNoteLink?(file, heading) }
            else if let heading, let location = markdownLayout.headingLocation(for: heading) { jumpToHeading(at: location) }
        }
    }

    func toggleHeadingFold(_ id: Int) {
        guard markedTextRange == nil else { return }
        let selection = markdownLayout.selectionOutsideFold(id, selection: selectedRange)
        let y = uncoveredMinY - textContainerInset.top
        let anchor = preservedScrollAnchor ?? markdownLayout.viewportAnchor(at: y)
        guard markdownLayout.toggleHeadingFold(id) else { return }
        preservedScrollAnchor = anchor
        caretScrollAnimator.stop()
        if let selection { selectedRange = selection }
        renderMarkdown(force: true)
        scheduleCaretScroll()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }

        let x = EditorLayout.horizontalInset(viewport: bounds.width, writingWidth: writingWidth)
        let y = EditorLayout.verticalInset(
            viewport: uncoveredHeight, lineHeight: appliedFont?.lineHeight ?? 20, typewriterMode: typewriterMode
        )
        let insets = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        if textContainerInset != insets {
            textContainerInset = insets
            scheduleCaretScroll()
        }
        placeholder.frame = CGRect(x: x, y: y, width: bounds.width - 2 * x, height: appliedFont?.lineHeight ?? 20)
        placeholder.isHidden = !text.isEmpty
        let gutterFrame = bounds
        if gutter.frame != gutterFrame {
            gutter.frame = gutterFrame
            gutter.setNeedsDisplay()
        }
        if markdownLayout.previewWidthChanged {
            scheduleCaretScroll()
        }
        if slashMenu?.query != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.slashMenu?.reposition(to: self.slashAnchor())
            }
        }
    }

    override func paste(_ sender: Any?) {
        let clipboard = UIPasteboard.general
        if !clipboard.hasStrings, let png = clipboard.image?.pngData(),
           let markdown = try? markdownLayout.images.savePNG(png) {
            insertText(markdown + "\n")
        } else {
            super.paste(sender)
        }
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(undoEdit) { return isEditable && undoManager?.canUndo == true }
        if action == #selector(redoEdit) { return isEditable && undoManager?.canRedo == true }
        if action == #selector(paste(_:)), isEditable, UIPasteboard.general.hasImages { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    func textDroppableView(_ view: UIView & UITextDroppable, proposalForDrop drop: UITextDropRequest) -> UITextDropProposal {
        if isEditable, drop.dropSession.hasItemsConforming(toTypeIdentifiers: [
            UTType.image.identifier, UTType.fileURL.identifier
        ]) {
            return UITextDropProposal(operation: .copy)
        }
        return drop.suggestedProposal
    }

    func textPasteConfigurationSupporting(_ view: UITextPasteConfigurationSupporting, transform item: UITextPasteItem) {
        let provider = item.itemProvider
        let identifier = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
        guard identifier != nil || provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else {
            item.setDefaultResult()
            return
        }
        Task { [weak self] in
            let markdown: String?
            if let identifier {
                let data: Data? = await withCheckedContinuation { continuation in
                    provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, _ in
                        continuation.resume(returning: data)
                    }
                }
                markdown = data.flatMap { data in
                    guard let self else { return nil }
                    return try? self.markdownLayout.images.saveImage(data)
                }
            } else {
                let url: URL? = await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { value, _ in
                        if let url = value as? URL {
                            continuation.resume(returning: url)
                        } else if let data = value as? Data {
                            continuation.resume(returning: URL(dataRepresentation: data, relativeTo: nil))
                        } else {
                            continuation.resume(returning: nil)
                        }
                    }
                }
                markdown = url.flatMap { url in
                    guard let self, url.isFileURL else { return nil }
                    return try? self.markdownLayout.images.importImage(from: url)
                }
            }
            if let markdown {
                item.setResult(string: markdown + "\n")
            } else {
                item.setDefaultResult()
            }
        }
    }

    func textView(
        _ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        guard let link = markdownLayout.link(at: range.location) else { return nil }
        let open = UIAction(title: "Open Link", image: Lucide.nativeImage("external-link")) { [weak self] _ in
            self?.follow(link)
        }
        return UIMenu(children: suggestedActions + [open])
    }

    func textViewDidChange(_ textView: UITextView) {
        guard !rendering else { return }
        preservedScrollAnchor = nil
        placeholder.isHidden = !text.isEmpty
        renderMarkdown()
        onChange?(text)
        updateSlashMenu()
        if typewriterMode {
            scheduleCaretScroll(animated: true)
        }
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        onSelectionChange?(selectedRange)
        renderMarkdown()
        updateSlashMenu()
        if typewriterMode {
            scheduleCaretScroll(animated: true)
        }
    }

    override func insertText(_ text: String) {
        if text == "`", markedTextRange == nil, let edit = markdownLayout.fenceInsertion(at: selectedRange) {
            applyFenceInsertion(edit)
            return
        }
        if text == "\n", markedTextRange == nil {
            if slashMenu?.query != nil, slashMenu?.chooseSelected() == true { return }
            if let edit = markdownLayout.returnEdit(at: selectedRange) {
                applyReturnEdit(edit)
                return
            }
        }
        super.insertText(text)
    }

    override func deleteBackward() {
        let selection = selectedRange
        if selection.length == 0, selection.location > 0,
           expandFoldsForEdit(NSRange(location: selection.location - 1, length: 1)) { return }
        super.deleteBackward()
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        if expandFoldsForEdit(range) { return false }
        if text == "`", range == selectedRange, markedTextRange == nil,
           let edit = markdownLayout.fenceInsertion(at: range) {
            let source = self.text
            DispatchQueue.main.async { [weak self] in
                guard let self, self.text == source, self.selectedRange == range, self.markedTextRange == nil else { return }
                self.applyFenceInsertion(edit)
            }
            return false
        }
        guard text == "\n", range == selectedRange, markedTextRange == nil else { return true }
        // UIKit is still handling the Return key's edit. Insert after that transaction has ended.
        if let slashMenu, let query = slashMenu.query, slashMenu.matches.indices.contains(slashMenu.selectedIndex) {
            let command = slashMenu.matches[slashMenu.selectedIndex]
            DispatchQueue.main.async { [weak slashMenu] in
                guard let slashMenu, slashMenu.query == query else { return }
                slashMenu.choose(command)
            }
            return false
        }

        guard let edit = markdownLayout.returnEdit(at: range) else { return true }
        let source = self.text
        DispatchQueue.main.async { [weak self] in
            guard let self, self.text == source, self.selectedRange == range, self.markedTextRange == nil else { return }
            self.applyReturnEdit(edit)
        }
        return false
    }

    private func expandFoldsForEdit(_ range: NSRange) -> Bool {
        guard markdownLayout.expandFolds(touching: range) else { return false }
        renderMarkdown(force: true)
        return true
    }

    private func applyReturnEdit(_ edit: MarkdownDocument.ReturnEdit) {
        if selectedRange != edit.range { selectedRange = edit.range }
        if edit.replacement.isEmpty {
            super.deleteBackward()
        } else {
            super.insertText(edit.replacement)
        }
    }

    private func applyFenceInsertion(_ edit: MarkdownDocument.FenceInsertion) {
        let end = selectedRange.location + edit.text.utf16.count
        super.insertText(edit.text)
        if selectedRange.location == end {
            selectedRange = edit.caret
        }
    }

    override var keyCommands: [UIKeyCommand]? {
        let history = [
            keyCommand(for: .noteUndo, title: "", action: #selector(undoEdit)),
            keyCommand(for: .noteRedo, title: "", action: #selector(redoEdit))
        ]
        let writing = WritingShortcut.bindings.enumerated().compactMap { index, binding -> UIKeyCommand? in
            if case .indent = binding.action, markdownLayout.shortcutEdit(binding.action, at: selectedRange) == nil { return nil }
            return keyCommand(for: binding.shortcut, title: binding.action.title,
                              action: #selector(performWritingShortcut(_:)), propertyList: index)
        }
        let commands = history + writing + (super.keyCommands ?? [])
        guard slashMenu?.query != nil else { return commands }
        let navigation = [
            UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(previousSlashCommand)),
            UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(nextSlashCommand)),
            UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(dismissSlashMenu))
        ]
        for command in navigation { command.wantsPriorityOverSystemBehavior = true }
        return navigation + commands
    }

    private func keyCommand(for shortcut: KeyboardShortcut, title: String, action: Selector, propertyList: Int? = nil) -> UIKeyCommand {
        var flags: UIKeyModifierFlags = []
        if shortcut.modifiers.contains(.control) { flags.insert(.control) }
        if shortcut.modifiers.contains(.option) { flags.insert(.alternate) }
        if shortcut.modifiers.contains(.shift) { flags.insert(.shift) }
        if shortcut.modifiers.contains(.command) { flags.insert(.command) }
        let input: String
        switch shortcut.key {
        case .upArrow: input = UIKeyCommand.inputUpArrow
        case .downArrow: input = UIKeyCommand.inputDownArrow
        case .leftArrow: input = UIKeyCommand.inputLeftArrow
        case .rightArrow: input = UIKeyCommand.inputRightArrow
        default: input = String(shortcut.key.character)
        }
        let command = UIKeyCommand(title: title, action: action, input: input, modifierFlags: flags, propertyList: propertyList)
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    @objc private func undoEdit() { undoManager?.undo() }
    @objc private func redoEdit() { undoManager?.redo() }
    @objc private func performWritingShortcut(_ command: UIKeyCommand) {
        guard let index = command.propertyList as? Int, WritingShortcut.bindings.indices.contains(index), markedTextRange == nil else { return }
        let shortcut = WritingShortcut.bindings[index].action
        switch shortcut {
        case .moveHeading(let forward):
            if let heading = markdownLayout.adjacentHeading(to: selectedRange.location, forward: forward) {
                jumpToHeading(at: heading)
            }
        case .foldHeading(let collapsed):
            if let id = markdownLayout.headingToFold(at: selectedRange.location, collapsed: collapsed) {
                toggleHeadingFold(id)
            }
        case .bold, .italic, .link, .heading, .task, .indent:
            guard isEditable, let edit = markdownLayout.shortcutEdit(shortcut, at: selectedRange) else { return }
            applyShortcutEdit(edit)
        default:
            _ = onShortcut?(shortcut)
        }
    }

    private func applyShortcutEdit(_ edit: MarkdownDocument.ShortcutEdit) {
        selectedRange = edit.range
        super.insertText(edit.replacement)
        if selectedRange.location == edit.range.location + edit.replacement.utf16.count {
            selectedRange = edit.selection
        }
    }

    private func toggleCheckbox(_ edit: MarkdownDocument.ShortcutEdit) {
        let viewport = contentOffset
        let anchor = markdownLayout.viewportAnchor(at: uncoveredMinY - textContainerInset.top)
        applyShortcutEdit(edit)
        if selectedRange != edit.selection { selectedRange = edit.selection }
        caretScrollAnimator.stop()
        preservedScrollAnchor = anchor
        setContentOffset(viewport, animated: false)
        scheduleCaretScroll()
    }

    @objc private func previousSlashCommand() { slashMenu?.moveSelection(by: -1) }
    @objc private func nextSlashCommand() { slashMenu?.moveSelection(by: 1) }
    @objc private func dismissSlashMenu() { slashMenu?.dismiss() }

    func insert(_ command: SlashCommand, replacing range: NSRange) {
        guard NSMaxRange(range) <= text.utf16.count else { return }
        let snippet = command.snippet
        selectedRange = range
        insertText(snippet.text)
        selectedRange = NSRange(location: range.location + snippet.selection.location, length: snippet.selection.length)
        becomeFirstResponder()
    }

    private func updateSlashMenu() {
        guard let menu = slashMenu else { return }
        let query = markedTextRange != nil || markdownLayout.isInsideCodeBlock(selectedRange)
            ? nil
            : SlashCommandMenu.query(in: text, at: selectedRange)
        menu.update(query, at: query == nil ? .zero : slashAnchor())
    }

    private func slashAnchor() -> CGRect {
        guard let position = selectedTextRange?.end else { return .zero }
        return caretRect(for: position).offsetBy(dx: -bounds.minX, dy: -bounds.minY)
    }

    private func renderMarkdown(force: Bool = false) {
        guard !rendering, markedTextRange == nil, let fonts = appliedFonts else { return }
        rendering = true
        let palette = theme.palette
        let previousFolds = markdownLayout.foldedCharacters
        let redrawn = markdownLayout.render(
            at: selectedRange, font: fonts.body, headingFont: fonts.heading, codeFont: fonts.code, palette: palette,
            dimsParagraphs: dimsParagraphs, writingDirection: writingDirection, force: force
        )
        let format = markdownLayout.typingFormat(at: selectedRange.location)
        let base = format.isCode ? fonts.code : fonts.body
        let font = format.usesPersianFont ? BundledEditorFonts.persianFallback(for: base) : base
        if redrawn || typingAttributes[.font] as? UIFont != font ||
            (typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.baseWritingDirection != format.direction {
            typingAttributes = [
                .font: font, .foregroundColor: palette.inkColor,
                .paragraphStyle: MarkdownLayoutManager.paragraphStyle(direction: format.direction)
            ]
            placeholder.textAlignment = format.isRightToLeft ? .right : .left
        }
        if redrawn {
            gutter.setNeedsDisplay()
            if previousFolds != markdownLayout.foldedCharacters { scheduleCaretScroll() }
        }
        rendering = false
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        caretScrollAnimator.stop()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { caretScrollAnimator.stop() }
    }

    private func scheduleCaretScroll(animated: Bool = false) {
        guard !scrollScheduled else { return }
        scrollScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.adjustScrollForCaret(animated: animated)
            self.scrollScheduled = false
        }
    }

    private func adjustScrollForCaret(animated: Bool) {
        let headingJump = headingJumpPending
        headingJumpPending = false
        layoutIfNeeded()
        if markdownLayout.previewWidthChanged {
            renderMarkdown()
            layoutIfNeeded()
        }
        if typewriterMode || headingJump || textScrollOffsetOnExit != nil || preservedScrollAnchor != nil {
            layoutManager.ensureLayout(for: textContainer)
            layoutIfNeeded()
        }
        if let anchor = preservedScrollAnchor, !headingJump {
            preservedScrollAnchor = nil
            textScrollOffsetOnExit = nil
            scrollVertically(to: markdownLayout.viewportTop(for: anchor) + textContainerInset.top)
            return
        }
        preservedScrollAnchor = nil
        guard typewriterMode else {
            if let offset = textScrollOffsetOnExit {
                textScrollOffsetOnExit = nil
                scrollVertically(to: offset + textContainerInset.top)
            }
            if headingJump, let position = selectedTextRange?.start {
                scrollRectToVisible(caretRect(for: position).insetBy(dx: 0, dy: -8), animated: false)
            } else {
                scrollRangeToVisible(selectedRange)
            }
            return
        }

        guard let position = selectedTextRange?.end else { return }
        let caret = caretRect(for: position)
        scrollVertically(to: caret.midY - uncoveredHeight / 2, animated: animated)
    }

    private func scrollVertically(to y: CGFloat, animated: Bool = false) {
        let limit = max(-barInsets.top, contentSize.height - bounds.height)
        let target = min(limit, max(-barInsets.top, y - barInsets.top))
        if animated, !UIAccessibility.isReduceMotionEnabled, !isDragging, !isDecelerating,
           abs(target - contentOffset.y) >= 1 {
            caretScrollAnimator.animate(from: contentOffset.y, to: target)
        } else {
            caretScrollAnimator.stop()
            setContentOffset(CGPoint(x: 0, y: target), animated: false)
        }
    }
}

private final class EditorGutterView: UIView {
    weak var editor: MobileWritingView?
    var onToggle: ((Int) -> Void)?
    var onToggleCheckbox: ((MarkdownDocument.ShortcutEdit) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(activateControl(_:))))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) && (heading(at: point) != nil || checkboxEdit(at: point) != nil)
    }

    @objc private func activateControl(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: self)
        if let id = heading(at: point) { onToggle?(id) }
        else if let edit = checkboxEdit(at: point) { onToggleCheckbox?(edit) }
    }

    private func heading(at point: CGPoint) -> Int? {
        guard let editor, let layout = editor.layoutManager as? MarkdownLayoutManager else { return nil }
        let origin = CGPoint(x: editor.textContainerInset.left - frame.minX, y: editor.textContainerInset.top - frame.minY)
        return layout.headingFold(at: point, origin: origin)
    }

    private func checkboxEdit(at point: CGPoint) -> MarkdownDocument.ShortcutEdit? {
        guard let editor, editor.isEditable, editor.markedTextRange == nil,
              let layout = editor.layoutManager as? MarkdownLayoutManager else { return nil }
        let origin = CGPoint(x: editor.textContainerInset.left - frame.minX, y: editor.textContainerInset.top - frame.minY)
        return layout.checkboxEdit(at: point, origin: origin, selection: editor.selectedRange)
    }

    override func draw(_ rect: CGRect) {
        guard let editor, let layout = editor.layoutManager as? MarkdownLayoutManager else { return }
        let origin = CGPoint(x: editor.textContainerInset.left - frame.minX, y: editor.textContainerInset.top - frame.minY)
        layout.drawHeadingLabels(in: rect, at: origin)
    }
}
#endif
