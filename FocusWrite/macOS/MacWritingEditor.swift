#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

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

extension Notification.Name {
    /// Sent with the window as its object, around the animation that shows or hides columns.
    static let columnsWillAnimate = Notification.Name("FocusWriteColumnsWillAnimate")
    static let columnsDidAnimate = Notification.Name("FocusWriteColumnsDidAnimate")
}

final class WritingScrollView: NSScrollView, NSTextViewDelegate {
    let editor: WritingTextView
    weak var finder: NoteFindSession?
    var onChange: ((String) -> Void)?
    var onSelectionChange: ((NSRange) -> Void)?
    var openNoteLink: ((String, String?) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?
    private var lastHeadingRequest: UUID?

    var barInsets = VerticalInsets() {
        didSet {
            guard barInsets != oldValue else { return }
            preserveTypewriterReadingPosition(insets: oldValue)
            let wasAtTop = contentView.bounds.minY <= -oldValue.top
            contentInsets = NSEdgeInsets(top: barInsets.top, left: 0, bottom: barInsets.bottom, right: 0)
            if wasAtTop, !typewriterMode { scrollClip(to: constrainedScrollOrigin(y: -barInsets.top)) }
            needsLayout = true
        }
    }

    /// The part of the text view that no bar covers.
    private var uncoveredBounds: NSRect { uncoveredBounds(insets: barInsets) }

    private func uncoveredBounds(insets: VerticalInsets) -> NSRect {
        var bounds = contentView.bounds
        bounds.origin.y += insets.top
        bounds.size.height = max(0, bounds.height - insets.top - insets.bottom)
        return bounds
    }

    private var writingWidth = WritingWidth.medium
    private var writingDirection = WritingDirection.automatic
    private var dimsParagraphs = false
    private var typewriterMode = false
    private var appliedFonts: EditorFonts?
    private var appliedFont: NSFont? { appliedFonts?.body }
    fileprivate let markdownLayout: MarkdownLayoutManager
    private let gutter = EditorGutterView()
    private var theme = EditorTheme.system
    private var rendering = false
    private var scrollScheduled = false
    private let caretScrollAnimator = TypewriterScrollAnimator()
    private var needsTextResize = false
    private var lastViewportSize: NSSize = .zero
    private var textScrollOffsetOnExit: CGFloat?
    private var preservedScrollAnchor: MarkdownLayoutManager.ViewportAnchor?
    private struct Reading {
        let anchor: MarkdownLayoutManager.ViewportAnchor
        /// The insertion point was visible, so it has to stay visible.
        let followsCaret: Bool
        var scrollY: CGFloat = 0
        var textLength = 0
    }
    private var lastReading: Reading?
    private var pendingReading: Reading?
    private var needsFocus = false
    /// Keeps the lines as they are while the sidebars move. Wrapping a long note again on every frame is too slow.
    private var holdsTextWidth = false
    private static let longNoteLength = 15_000

    init() {
        let storage = NSTextStorage()
        let layout = MarkdownLayoutManager()
        markdownLayout = layout
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        // `updateInsets` sets the width. Following the view would lay the text out again on every frame of a resize, even
        // when only the margins change.
        container.widthTracksTextView = false
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        editor = WritingTextView(frame: .zero, textContainer: container)

        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
        automaticallyAdjustsContentInsets = false
        contentView.drawsBackground = false

        editor.delegate = self
        editor.drawsBackground = false
        editor.isRichText = false
        editor.importsGraphics = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.registerForDraggedTypes(editor.acceptableDragTypes)
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.minSize = .zero
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]
        editor.setAccessibilityLabel("Note editor")
        documentView = editor
        caretScrollAnimator.onScroll = { [weak self] y in
            guard let self else { return }
            self.scrollClip(to: self.constrainedScrollOrigin(y: y))
        }
        gutter.editor = editor
        gutter.clipsToBounds = true
        gutter.onToggle = { [weak self] id in self?.toggleHeadingFold(id) }
        gutter.onToggleCheckbox = { [weak self] edit in self?.toggleCheckbox(edit) }
        editor.followLink = { [weak self] link in self?.follow(link) }
        editor.onShortcut = { [weak self] shortcut in self?.performShortcut(shortcut) ?? false }
        addSubview(gutter, positioned: .above, relativeTo: contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(columnsWillAnimate), name: .columnsWillAnimate, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(columnsDidAnimate), name: .columnsDidAnimate, object: nil)
        markdownLayout.images.onChange = { [weak self] in
            guard let self else { return }
            self.renderMarkdown(force: true)
            self.needsTextResize = true
            self.scheduleCaretScroll()
        }
        markdownLayout.diagrams.onChange = { [weak self] in
            guard let self else { return }
            let y = self.uncoveredBounds.minY - self.editor.textContainerOrigin.y
            self.preservedScrollAnchor = self.preservedScrollAnchor ?? self.markdownLayout.viewportAnchor(at: y)
            self.renderMarkdown(force: true)
            self.needsTextResize = true
            self.scheduleCaretScroll()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func configure(
        font: NSFont, headingFont: NSFont? = nil, codeFont: NSFont? = nil,
        width: WritingWidth, theme: EditorTheme, dimsParagraphs: Bool, typewriterMode: Bool,
        writingDirection: WritingDirection = .automatic
    ) {
        let fonts = EditorFonts(body: font, heading: headingFont, code: codeFont)
        let fontChanged = appliedFonts != fonts
        let themeChanged = self.theme != theme
        let directionChanged = self.writingDirection != writingDirection
        let modeChanged = typewriterMode != self.typewriterMode
        let geometryChanged = fontChanged || width != writingWidth || modeChanged || directionChanged
        let focusChanged = dimsParagraphs != self.dimsParagraphs
        if modeChanged {
            textScrollOffsetOnExit = typewriterMode ? nil : uncoveredBounds.minY - editor.textContainerOrigin.y
        } else if geometryChanged {
            preserveTypewriterReadingPosition()
        }
        writingWidth = width
        self.writingDirection = writingDirection
        self.theme = theme
        self.dimsParagraphs = dimsParagraphs
        self.typewriterMode = typewriterMode
        appliedFonts = fonts

        if fontChanged {
            editor.font = font
        }
        if fontChanged || directionChanged {
            editor.defaultParagraphStyle = MarkdownLayoutManager.paragraphStyle(
                direction: writingDirection == .rightToLeft ? .rightToLeft : .leftToRight
            )
        }
        if fontChanged || themeChanged {
            editor.palette = theme.palette
            editor.insertionPointColor = editor.palette.accentColor
        }
        if fontChanged || themeChanged || focusChanged || directionChanged {
            renderMarkdown(force: fontChanged || themeChanged)
        }
        if geometryChanged {
            caretScrollAnimator.stop()
            updateInsets()
            if typewriterMode, window != nil {
                needsTextResize = true
                updateCaretScroll(animated: false)
            } else {
                scheduleCaretScroll()
            }
        }
    }

    /// Shows rendered text that can be selected but not edited. It never contacts a server the text points to.
    func showReadOnly(_ text: String, imageDirectory: URL) {
        markdownLayout.images.directory = imageDirectory
        markdownLayout.images.loadsRemoteImages = false
        markdownLayout.revealsSource = false
        editor.isEditable = false
        editor.string = text
    }

    func updateSource(_ text: String) {
        guard editor.string != text else { return }
        preservedScrollAnchor = nil
        let caret = editor.selectedRange().location
        let location = caret == editor.string.utf16.count ? text.utf16.count : min(caret, text.utf16.count)
        editor.breakUndoCoalescing()
        editor.string = text
        editor.undoManager?.removeAllActions()
        editor.setSelectedRange(NSRange(location: location, length: 0))
        renderMarkdown()
    }

    func jumpToHeading(at location: Int) {
        guard location < editor.string.utf16.count, !editor.hasMarkedText() else { return }
        preservedScrollAnchor = nil
        window?.makeFirstResponder(editor)
        editor.setSelectedRange(NSRange(location: location, length: 0))
        renderMarkdown()
        scheduleCaretScroll()
    }

    func revealSearchMatch(_ match: NSRange?) {
        guard markdownLayout.setSearchMatch(match), let match, NSMaxRange(match) <= editor.string.utf16.count else { return }
        preservedScrollAnchor = nil
        editor.setSelectedRange(match)
        renderMarkdown()
        scheduleCaretScroll()
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        guard !editor.hasMarkedText() else { return false }
        let selection = editor.selectedRange()
        switch shortcut {
        case .moveHeading(let forward):
            if let heading = markdownLayout.adjacentHeading(to: selection.location, forward: forward) {
                jumpToHeading(at: heading)
            }
        case .foldHeading(let collapsed):
            if let id = markdownLayout.headingToFold(at: selection.location, collapsed: collapsed) {
                toggleHeadingFold(id)
            }
        case .bold, .italic, .link, .heading, .task, .indent:
            guard editor.isEditable, editor.selectedRanges.count == 1,
                  let edit = markdownLayout.shortcutEdit(shortcut, at: selection) else { return false }
            applyShortcutEdit(edit)
        default:
            return onShortcut?(shortcut) ?? false
        }
        return true
    }

    private func applyShortcutEdit(_ edit: MarkdownDocument.ShortcutEdit) {
        editor.breakUndoCoalescing()
        editor.insertText(edit.replacement, replacementRange: edit.range)
        if editor.selectedRange().location == edit.range.location + edit.replacement.utf16.count {
            editor.setSelectedRange(edit.selection)
        }
        editor.breakUndoCoalescing()
    }

    private func toggleCheckbox(_ edit: MarkdownDocument.ShortcutEdit) {
        let viewport = contentView.bounds.origin
        let anchor = markdownLayout.viewportAnchor(at: uncoveredBounds.minY - editor.textContainerOrigin.y)
        editor.breakUndoCoalescing()
        guard editor.performValidatedReplacement(in: edit.range, with: NSAttributedString(string: edit.replacement)) else { return }
        editor.breakUndoCoalescing()
        if editor.selectedRange() != edit.selection { editor.setSelectedRange(edit.selection) }
        caretScrollAnimator.stop()
        preservedScrollAnchor = anchor
        scrollClip(to: viewport)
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
        case .external(let url): NSWorkspace.shared.open(url)
        case .note(let file, let heading):
            if let file { openNoteLink?(file, heading) }
            else if let heading, let location = markdownLayout.headingLocation(for: heading) { jumpToHeading(at: location) }
        }
    }

    func toggleHeadingFold(_ id: Int) {
        guard !editor.hasMarkedText() else { return }
        let selection = markdownLayout.selectionOutsideFold(id, selection: editor.selectedRange())
        let y = uncoveredBounds.minY - editor.textContainerOrigin.y
        let anchor = preservedScrollAnchor ?? markdownLayout.viewportAnchor(at: y)
        guard markdownLayout.toggleHeadingFold(id) else { return }
        preservedScrollAnchor = anchor
        caretScrollAnimator.stop()
        if let selection { editor.setSelectedRange(selection) }
        renderMarkdown(force: true)
        scheduleCaretScroll()
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size {
            preserveTypewriterReadingPosition()
            // AppKit may scroll while it resizes the views, so read the position first.
            pendingReading = pendingReading ?? currentReading()
        }
        super.setFrameSize(newSize)
    }

    override func layout() {
        super.layout()
        let viewport = uncoveredBounds.size
        let viewportChanged = viewport != lastViewportSize
        let reading = viewportChanged ? pendingReading ?? currentReading() : nil
        pendingReading = nil
        lastViewportSize = viewport
        let insetsChanged = updateInsets()
        if typewriterMode, viewportChanged || insetsChanged {
            needsTextResize = true
            updateCaretScroll(animated: false)
        } else if let reading, !scrollScheduled {
            restore(reading)
        } else if insetsChanged || markdownLayout.previewWidthChanged {
            scheduleCaretScroll()
        }
        gutter.frame = contentView.frame
    }

    /// What to keep in place while the editor changes size: the top of the note, the line with the insertion point, or the
    /// first visible line.
    private func currentReading() -> Reading? {
        guard !typewriterMode, lastViewportSize.width > 0, !scrollScheduled, preservedScrollAnchor == nil,
              !caretScrollAnimator.isAnimating else { return nil }
        let scrollY = contentView.bounds.minY
        // Sizes change in many small steps. Measuring again after each one would let the text drift.
        if let lastReading, lastReading.scrollY == scrollY, lastReading.textLength == markdownLayout.textStorage?.length {
            return lastReading
        }
        let origin = editor.textContainerOrigin.y
        let top = uncoveredBounds.minY - origin
        // The editor may already be shorter, so check what was visible before.
        let caret = markdownLayout.viewportAnchor(
            character: NSMaxRange(editor.selectedRange()), top: top, bottom: top + lastViewportSize.height
        )
        if scrollY <= -barInsets.top + 1 { return Reading(anchor: .offset(-origin), followsCaret: caret != nil) }
        return Reading(anchor: caret ?? markdownLayout.viewportAnchor(at: top), followsCaret: caret != nil)
    }

    private func restore(_ reading: Reading) {
        preservedScrollAnchor = reading.anchor
        updateCaretScroll(animated: false)
        if reading.followsCaret { editor.scrollRangeToVisible(NSRange(location: NSMaxRange(editor.selectedRange()), length: 0)) }
        var reading = reading
        reading.scrollY = contentView.bounds.minY
        reading.textLength = markdownLayout.textStorage?.length ?? 0
        lastReading = reading
    }

    @objc private func columnsWillAnimate(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        holdsTextWidth = editor.textStorage.map { $0.length > Self.longNoteLength } ?? false
    }

    @objc private func columnsDidAnimate(_ notification: Notification) {
        guard holdsTextWidth, notification.object as? NSWindow === window else { return }
        let reading = currentReading()
        holdsTextWidth = false
        updateInsets()
        if let reading { restore(reading) } else { scheduleCaretScroll() }
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        gutter.refresh()
        if editor.slashMenu?.query != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.editor.slashMenu?.reposition(to: self.slashAnchor())
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            caretScrollAnimator.stop()
        } else if needsFocus {
            focusWhenReady()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        caretScrollAnimator.stop()
        super.scrollWheel(with: event)
    }

    func focusWhenReady() {
        needsFocus = true
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, self.needsFocus else { return }
            self.needsFocus = false
            guard self.finder?.isPresented != true else { return }
            window.makeFirstResponder(self.editor)
        }
    }

    func textDidChange(_ notification: Notification) {
        guard !rendering else { return }
        preservedScrollAnchor = nil
        renderMarkdown()
        onChange?(editor.string)
        editor.needsDisplay = true
        updateSlashMenu()
        if typewriterMode {
            scheduleCaretScroll(animated: true)
        }
    }

    func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
        guard markdownLayout.expandFolds(touching: affectedCharRange) else { return true }
        renderMarkdown(force: true)
        return false
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        onSelectionChange?(editor.selectedRange())
        renderMarkdown()
        updateSlashMenu()
        if typewriterMode {
            scheduleCaretScroll(animated: true)
        }
    }

    private func updateSlashMenu() {
        guard let menu = editor.slashMenu else { return }
        let selection = editor.selectedRange()
        let query = editor.hasMarkedText() || markdownLayout.isInsideCodeBlock(selection)
            ? nil
            : SlashCommandMenu.query(in: editor.string, at: selection)
        menu.update(query, at: query == nil ? .zero : slashAnchor())
    }

    private func slashAnchor() -> CGRect {
        guard let window else { return .zero }
        let screen = editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil)
        guard screen.height > 0 else { return .zero }
        let rect = convert(window.convertFromScreen(screen), from: nil)
        return CGRect(x: rect.minX - bounds.minX, y: isFlipped ? rect.minY - bounds.minY : bounds.maxY - rect.maxY,
                      width: rect.width, height: rect.height)
    }

    @discardableResult
    private func updateInsets() -> Bool {
        let viewport = uncoveredBounds.size
        guard viewport.width > 0, viewport.height > 0 else { return false }

        let lineHeight = appliedFont.flatMap { editor.layoutManager?.defaultLineHeight(for: $0) } ?? 20
        var insets = NSSize(
            width: EditorLayout.horizontalInset(viewport: viewport.width, writingWidth: writingWidth),
            height: EditorLayout.verticalInset(
                viewport: viewport.height, lineHeight: lineHeight, typewriterMode: typewriterMode
            )
        )
        var containerWidth = max(0, viewport.width - 2 * insets.width)
        if holdsTextWidth, let width = editor.textContainer?.size.width {
            containerWidth = width
            insets.width = max(32, floor((viewport.width - width) / 2))
        }
        let insetsChanged = insets != editor.textContainerInset
        let minimumChanged = editor.minSize.height != viewport.height

        if minimumChanged {
            editor.minSize = NSSize(width: 0, height: viewport.height)
        }
        if let container = editor.textContainer, container.size.width != containerWidth {
            container.size.width = containerWidth
            needsTextResize = true
        }
        if insetsChanged {
            editor.textContainerInset = insets
            needsTextResize = true
            editor.needsDisplay = true
            gutter.refresh()
        }
        return insetsChanged || minimumChanged
    }

    private func renderMarkdown(force: Bool = false) {
        guard !rendering, !editor.hasMarkedText(), let fonts = appliedFonts else { return }
        rendering = true
        let previousFolds = markdownLayout.foldedCharacters
        let redrawn = markdownLayout.render(
            at: editor.selectedRange(), font: fonts.body, headingFont: fonts.heading, codeFont: fonts.code, palette: editor.palette,
            dimsParagraphs: dimsParagraphs, writingDirection: writingDirection, force: force
        )
        let format = markdownLayout.typingFormat(at: editor.selectedRange().location)
        let base = format.isCode ? fonts.code : fonts.body
        let font = format.usesPersianFont ? BundledEditorFonts.persianFallback(for: base) : base
        if redrawn || editor.typingAttributes[.font] as? NSFont != font ||
            (editor.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.baseWritingDirection != format.direction {
            editor.typingAttributes = [
                .font: font, .foregroundColor: editor.palette.inkColor,
                .paragraphStyle: MarkdownLayoutManager.paragraphStyle(direction: format.direction)
            ]
        }
        if redrawn {
            editor.needsDisplay = true
            gutter.refresh()
            if previousFolds != markdownLayout.foldedCharacters {
                needsTextResize = true
                scheduleCaretScroll()
            }
        }
        rendering = false
    }

    private func scheduleCaretScroll(animated: Bool = false) {
        guard !scrollScheduled else { return }
        scrollScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.updateCaretScroll(animated: animated)
            self.scrollScheduled = false
        }
    }

    private func updateCaretScroll(animated: Bool) {
        let refreshInsertionPoint = needsTextResize
        adjustScrollForCaret(animated: animated && !refreshInsertionPoint)
        if refreshInsertionPoint {
            // AppKit can retain the caret's old frame after the text container moves.
            editor.updateInsertionPointStateAndRestartTimer(true)
        }
    }

    private func preserveTypewriterReadingPosition(insets: VerticalInsets? = nil) {
        guard typewriterMode, window != nil, lastViewportSize.width > 0, !scrollScheduled,
              !caretScrollAnimator.isAnimating, preservedScrollAnchor == nil else { return }

        let viewport = uncoveredBounds(insets: insets ?? barInsets)
        let insertion = NSRange(location: NSMaxRange(editor.selectedRange()), length: 0)
        if let midpoint = caretMidpoint(at: insertion) {
            let covered = viewport.minY - contentView.bounds.minY
            let centered = constrainedScrollOrigin(y: midpoint - viewport.height / 2 - covered)
            if abs(centered.y - contentView.bounds.minY) <= 1 { return }
        }
        preservedScrollAnchor = markdownLayout.viewportAnchor(at: viewport.minY - editor.textContainerOrigin.y)
    }

    private func caretMidpoint(at insertion: NSRange) -> CGFloat? {
        guard let window = editor.window else { return nil }
        let rect = editor.firstRect(forCharacterRange: insertion, actualRange: nil)
        guard rect.height > 0 else { return nil }
        return editor.convert(window.convertFromScreen(rect), from: nil).midY
    }

    private func adjustScrollForCaret(animated: Bool) {
        if markdownLayout.previewWidthChanged {
            renderMarkdown()
            needsTextResize = true
        }
        if typewriterMode || textScrollOffsetOnExit != nil || preservedScrollAnchor != nil, let container = editor.textContainer {
            markdownLayout.ensureLayout(for: container)
        }
        if needsTextResize {
            needsTextResize = false
            editor.sizeToFit()
        }
        if let anchor = preservedScrollAnchor {
            preservedScrollAnchor = nil
            textScrollOffsetOnExit = nil
            scrollVertically(to: markdownLayout.viewportTop(for: anchor) + editor.textContainerOrigin.y)
            return
        }
        let selection = editor.selectedRange()
        guard typewriterMode else {
            if let offset = textScrollOffsetOnExit {
                textScrollOffsetOnExit = nil
                scrollVertically(to: offset + editor.textContainerOrigin.y)
            }
            editor.scrollRangeToVisible(selection)
            return
        }

        guard editor.window != nil else { return }
        let insertion = NSRange(location: NSMaxRange(selection), length: 0)
        // AppKit places the insertion point on the correct side of a soft wrap.
        var midpoint = caretMidpoint(at: insertion)
        if midpoint == nil {
            editor.scrollRangeToVisible(insertion)
            midpoint = caretMidpoint(at: insertion)
        }
        guard let midpoint else { return }
        scrollVertically(to: midpoint - uncoveredBounds.height / 2, animated: animated)
    }

    /// Scrolls until `y` is at the top of the uncovered part of the text view.
    private func scrollVertically(to y: CGFloat, animated: Bool = false) {
        let bounds = contentView.bounds
        let target = constrainedScrollOrigin(y: (y - barInsets.top).rounded())
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              abs(target.y - bounds.minY) >= 1 else {
            caretScrollAnimator.stop()
            scrollClip(to: target)
            return
        }
        caretScrollAnimator.animate(from: bounds.minY, to: target.y)
    }

    private func constrainedScrollOrigin(y: CGFloat) -> NSPoint {
        var bounds = contentView.bounds
        bounds.origin.y = y
        return contentView.constrainBoundsRect(bounds).origin
    }

    private func scrollClip(to origin: NSPoint) {
        guard origin != contentView.bounds.origin else { return }
        contentView.scroll(to: origin)
        reflectScrolledClipView(contentView)
    }
}

final class WritingTextView: NSTextView {
    private let noteUndoManager = UndoManager()
    var palette = EditorTheme.system.palette
    var slashMenu: SlashCommandMenu?
    var followLink: ((MarkdownLink) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?

    override var undoManager: UndoManager? { noteUndoManager }

    @objc func undo(_ sender: Any?) {
        breakUndoCoalescing()
        noteUndoManager.undo()
    }

    @objc func redo(_ sender: Any?) {
        breakUndoCoalescing()
        noteUndoManager.redo()
    }

    override func viewDidEndLiveResize() {
        // AppKit scrolls to its own idea of the reading position here. `WritingScrollView` has already kept the right one.
        let origin = enclosingScrollView?.contentView.bounds.origin
        super.viewDidEndLiveResize()
        guard let scrollView = enclosingScrollView, let origin, scrollView.contentView.bounds.origin != origin else { return }
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, handleUndoShortcut(event) || handleWritingShortcut(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if !handleUndoShortcut(event), !handleWritingShortcut(event) { super.keyDown(with: event) }
    }

    private func handleWritingShortcut(_ event: NSEvent) -> Bool {
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else { return false }
        let modifiers = shortcutModifiers(event.modifierFlags)
        let key = characters == "\u{19}" ? "\t" : characters.lowercased()
        guard let binding = WritingShortcut.bindings.first(where: { String($0.key.character) == key && $0.modifiers == modifiers }) else {
            return false
        }
        return onShortcut?(binding.action) ?? false
    }

    private func handleUndoShortcut(_ event: NSEvent) -> Bool {
        guard isEditable else { return false }
        let modifiers = shortcutModifiers(event.modifierFlags)
        let keys = [event.charactersIgnoringModifiers?.lowercased(), event.characters?.lowercased()]
        let undoShortcut = KeyboardShortcut.noteUndo
        let redoShortcut = KeyboardShortcut.noteRedo
        if modifiers == undoShortcut.modifiers, keys.contains(String(undoShortcut.key.character)) {
            undo(nil)
        } else if modifiers == redoShortcut.modifiers, keys.contains(String(redoShortcut.key.character)) {
            redo(nil)
        } else {
            return false
        }
        return true
    }

    private func shortcutModifiers(_ flags: NSEvent.ModifierFlags) -> EventModifiers {
        var modifiers: EventModifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    override func doCommand(by selector: Selector) {
        if let slashMenu, slashMenu.query != nil {
            switch selector {
            case #selector(moveUp(_:)):
                slashMenu.moveSelection(by: -1)
                return
            case #selector(moveDown(_:)):
                slashMenu.moveSelection(by: 1)
                return
            case #selector(insertNewline(_:)), #selector(insertTab(_:)):
                if slashMenu.chooseSelected() { return }
            case #selector(cancelOperation(_:)):
                slashMenu.dismiss()
                return
            default:
                break
            }
        }
        super.doCommand(by: selector)
    }

    override func moveToRightEndOfLine(_ sender: Any?) {
        let selection = selectedRange()
        guard selection.length == 0, selection.location != NSNotFound, !hasMarkedText() else {
            super.moveToRightEndOfLine(sender)
            return
        }
        var lineEnd = selection.location
        (string as NSString).getLineStart(nil, end: nil, contentsEnd: &lineEnd, for: selection)
        super.moveToRightEndOfLine(sender)
        if selectedRange().location > lineEnd {
            // TextKit can skip concealed Markdown at the next line's start when choosing an insertion point.
            let end = NSRange(location: lineEnd, length: 0)
            setSelectedRange(end)
            scrollRangeToVisible(end)
        }
    }

    override func insertNewline(_ sender: Any?) {
        if !hasMarkedText(), selectedRanges.count == 1,
           let edit = (layoutManager as? MarkdownLayoutManager)?.returnEdit(at: selectedRange()) {
            insertText(edit.replacement, replacementRange: edit.range)
        } else {
            super.insertNewline(sender)
        }
    }

    override func insertText(_ text: Any, replacementRange: NSRange) {
        let range = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
        if text as? String == "`", !hasMarkedText(), selectedRanges.count == 1,
           let edit = (layoutManager as? MarkdownLayoutManager)?.fenceInsertion(at: range) {
            super.insertText(edit.text, replacementRange: range)
            if selectedRange().location == range.location + edit.text.utf16.count {
                setSelectedRange(edit.caret)
            }
        } else {
            super.insertText(text, replacementRange: replacementRange)
        }
    }

    func insert(_ command: SlashCommand, replacing range: NSRange) {
        guard NSMaxRange(range) <= string.utf16.count else { return }
        let snippet = command.snippet
        insertText(snippet.text, replacementRange: range)
        setSelectedRange(NSRange(location: range.location + snippet.selection.location, length: snippet.selection.length))
        window?.makeFirstResponder(self)
    }

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        super.acceptableDragTypes + [.fileURL, .png, .tiff] +
            NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = super.draggingEntered(sender)
        return acceptsImageDrop(sender.draggingPasteboard) ? .copy : operation
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = super.draggingUpdated(sender)
        return acceptsImageDrop(sender.draggingPasteboard) ? .copy : operation
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        acceptsImageDrop(sender.draggingPasteboard) || super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let clipboard = sender.draggingPasteboard
        guard acceptsImageDrop(clipboard), let layout = layoutManager as? MarkdownLayoutManager else {
            return super.performDragOperation(sender)
        }
        let point = convert(sender.draggingLocation, from: nil)
        let range = NSRange(location: characterIndexForInsertion(at: point), length: 0)
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]
        let files = clipboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        let markdown = files.compactMap { try? layout.images.importImage(from: $0) }
        if !markdown.isEmpty {
            insertText(markdown.joined(separator: "\n") + "\n", replacementRange: range)
            return true
        }
        if let png = imageData(from: clipboard), let markdown = try? layout.images.savePNG(png) {
            insertText(markdown + "\n", replacementRange: range)
            return true
        }
        let promises = imagePromises(on: clipboard)
        guard !promises.isEmpty else { return false }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return false
        }
        setSelectedRange(range)
        for promise in promises {
            promise.receivePromisedFiles(atDestination: directory, options: [:], operationQueue: .main) { [weak self] url, error in
                MainActor.assumeIsolated {
                    guard error == nil else { return }
                    defer { try? FileManager.default.removeItem(at: url) }
                    guard let self, self.window != nil,
                          let markdown = try? layout.images.importImage(from: url) else { return }
                    self.insertText(markdown + "\n", replacementRange: self.selectedRange())
                }
            }
        }
        return true
    }

    private func acceptsImageDrop(_ clipboard: NSPasteboard) -> Bool {
        guard isEditable else { return false }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]
        return clipboard.canReadObject(forClasses: [NSURL.self], options: options) ||
            clipboard.availableType(from: [.png, .tiff]) != nil || !imagePromises(on: clipboard).isEmpty
    }

    private func imagePromises(on clipboard: NSPasteboard) -> [NSFilePromiseReceiver] {
        let promises = clipboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver] ?? []
        return promises.filter { promise in
            promise.fileTypes.contains { UTType($0)?.conforms(to: .image) == true }
        }
    }

    private func imageData(from clipboard: NSPasteboard) -> Data? {
        guard let image = NSImage(pasteboard: clipboard), let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = super.menu(for: event) else { return nil }
        addContextMenuIcons(to: menu)
        return menu
    }

    private static let contextMenuSymbols: [String: String] = [
        "undo:": "undo-2",
        "redo:": "redo-2",
        "cut:": "scissors",
        "copy:": "copy",
        "paste:": "clipboard",
        "pasteAsPlainText:": "clipboard-list",
        "selectAll:": "scan",
        "orderFrontFontPanel:": "type",
        "orderFrontColorPanel:": "palette",
        "showGuessPanel:": "whole-word",
        "checkSpelling:": "circle-check",
        "toggleContinuousSpellChecking:": "text-cursor",
        "toggleGrammarChecking:": "file-search",
        "toggleAutomaticSpellingCorrection:": "spell-check",
        "replaceQuotesInSelection:": "quote",
        "replaceDashesInSelection:": "minus",
        "replaceTextInSelection:": "arrow-left-right",
        "orderFrontSubstitutionsPanel:": "list-tree",
        "toggleSmartInsertDelete:": "clipboard-list",
        "toggleAutomaticQuoteSubstitution:": "quote",
        "toggleAutomaticDashSubstitution:": "minus",
        "toggleAutomaticLinkDetection:": "link",
        "toggleAutomaticDataDetection:": "scan-eye",
        "toggleAutomaticTextReplacement:": "arrow-left-right",
        "uppercaseWord:": "case-upper",
        "lowercaseWord:": "case-lower",
        "capitalizeWord:": "type",
        "startSpeaking:": "volume-2",
        "stopSpeaking:": "volume-x"
    ]

    private func addContextMenuIcons(to menu: NSMenu) {
        for item in menu.items {
            if let action = item.action {
                let name = NSStringFromSelector(action)
                let symbol = name == "changeLayoutOrientation:"
                    ? (item.tag == NSLayoutManager.TextLayoutOrientation.vertical.rawValue ? "move-vertical" : "move-horizontal")
                    : Self.contextMenuSymbols[name]
                if let symbol { item.image = Lucide.nativeImage(symbol) }
            }
            if let submenu = item.submenu { addContextMenuIcons(to: submenu) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), let layout = layoutManager as? MarkdownLayoutManager {
            let position = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
            if let link = layout.link(at: position), let followLink {
                followLink(link)
                return
            }
        }
        super.mouseDown(with: event)
    }

    override func paste(_ sender: Any?) {
        let clipboard = NSPasteboard.general
        if clipboard.string(forType: .string) == nil,
           let layout = layoutManager as? MarkdownLayoutManager,
           let png = imageData(from: clipboard),
           let markdown = try? layout.images.savePNG(png) {
            insertText(markdown + "\n", replacementRange: selectedRange())
        } else {
            super.paste(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) { return isEditable && noteUndoManager.canUndo }
        if item.action == #selector(redo(_:)) { return isEditable && noteUndoManager.canRedo }
        if item.action == #selector(paste(_:)), isEditable,
           NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isEditable, string.isEmpty, let font else { return }

        let direction = (typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.baseWritingDirection ?? .leftToRight
        let area = CGRect(origin: textContainerOrigin, size: CGSize(width: textContainer?.size.width ?? bounds.width, height: bounds.height))
        ("Start writing in Markdown…" as NSString).draw(in: area, withAttributes: [
            .font: font, .foregroundColor: palette.secondaryColor,
            .paragraphStyle: MarkdownLayoutManager.paragraphStyle(direction: direction)
        ])
    }
}

private final class EditorGutterView: NSView {
    weak var editor: NSTextView?
    var onToggle: ((Int) -> Void)?
    var onToggleCheckbox: ((MarkdownDocument.ShortcutEdit) -> Void)?
    private var checkboxTrackingAreas: [NSTrackingArea] = []

    override var isFlipped: Bool { true }

    func refresh() {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        updateCheckboxTrackingAreas()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard let editor, let layout = editor.layoutManager as? MarkdownLayoutManager else { return }
        let viewport = visibleRect.intersection(bounds)
        let origin = convert(editor.textContainerOrigin, from: editor)
        for region in layout.headingFoldRegions(in: viewport, at: origin) {
            addCursorRect(region.rect, cursor: .arrow)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateCheckboxTrackingAreas()
    }

    private func updateCheckboxTrackingAreas() {
        let rects: [CGRect]
        if let editor, editor.isEditable, let layout = editor.layoutManager as? MarkdownLayoutManager {
            let viewport = visibleRect.intersection(bounds)
            let origin = convert(editor.textContainerOrigin, from: editor)
            rects = layout.checkboxRegions(in: viewport, at: origin).map { $0.rect.intersection(viewport) }
        } else {
            rects = []
        }
        guard rects != checkboxTrackingAreas.map(\.rect) else { return }
        checkboxTrackingAreas.forEach(removeTrackingArea)
        checkboxTrackingAreas = rects.map { rect in
            NSTrackingArea(rect: rect, options: [.cursorUpdate, .mouseMoved, .activeInKeyWindow], owner: self, userInfo: nil)
        }
        checkboxTrackingAreas.forEach(addTrackingArea)
    }

    override func cursorUpdate(with event: NSEvent) {
        if isOverCheckbox(event) { NSCursor.pointingHand.set() }
        else { super.cursorUpdate(with: event) }
    }

    override func mouseMoved(with event: NSEvent) {
        if isOverCheckbox(event) { NSCursor.pointingHand.set() }
        else { super.mouseMoved(with: event) }
    }

    private func isOverCheckbox(_ event: NSEvent) -> Bool {
        let point = convert(event.locationInWindow, from: nil)
        return checkboxTrackingAreas.contains { $0.rect.contains(point) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let location = convert(point, from: superview)
        return heading(at: location) != nil || checkboxEdit(at: location) != nil ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if let id = heading(at: location) { onToggle?(id) }
        else if let edit = checkboxEdit(at: location) { onToggleCheckbox?(edit) }
    }

    private func heading(at point: NSPoint) -> Int? {
        guard bounds.contains(point), let editor, let layout = editor.layoutManager as? MarkdownLayoutManager else { return nil }
        return layout.headingFold(at: point, origin: convert(editor.textContainerOrigin, from: editor))
    }

    private func checkboxEdit(at point: NSPoint) -> MarkdownDocument.ShortcutEdit? {
        guard bounds.contains(point), let editor, editor.isEditable, !editor.hasMarkedText(),
              editor.selectedRanges.count == 1, let layout = editor.layoutManager as? MarkdownLayoutManager else { return nil }
        return layout.checkboxEdit(at: point, origin: convert(editor.textContainerOrigin, from: editor), selection: editor.selectedRange())
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let editor, let layout = editor.layoutManager as? MarkdownLayoutManager else { return }
        let origin = convert(editor.textContainerOrigin, from: editor)
        layout.drawHeadingLabels(in: dirtyRect, at: origin)
    }
}
#endif
