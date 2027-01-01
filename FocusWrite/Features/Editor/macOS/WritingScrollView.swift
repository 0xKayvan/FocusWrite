#if os(macOS)
import AppKit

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
    let markdownLayout: MarkdownLayoutManager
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
#endif
