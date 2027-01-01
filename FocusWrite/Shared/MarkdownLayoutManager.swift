import CoreText

#if os(macOS)
import AppKit
#else
import UIKit
#endif

final class MarkdownLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    enum ViewportAnchor {
        case line(location: Int, offset: CGFloat)
        case offset(CGFloat)
    }

    private struct Preview {
        let content: MarkdownPreview
        let isBlock: Bool
    }

    private struct BlockPanel {
        let range: NSRange
        let color: EditorColor
        var rail: EditorColor? = nil
        let topPadding: CGFloat
        var rightToLeft = false
        var depth = 1
    }

    private struct Decoration {
        let marker: MarkdownDocument.Marker
        var position: Int
        let indent: CGFloat
        let color: EditorColor
        var foldID: Int? = nil
        var rightToLeft = false
    }

    private var source: String?
    private var document = MarkdownDocument("")
    private var paragraphs: WritingParagraphs?
    private var writingDirection: WritingDirection?
    private var headings: [MarkdownDocument.Heading] = []
    private var folds: [Int: MarkdownDocument.Fold] = [:]
    private var foldOverrides: [Int: Bool] = [:]
    private var collapsedFoldIDs = Set<Int>()
    private(set) var foldedCharacters = IndexSet()
    private var revealed: Set<Int> = []
    private var activeParagraph: NSRange?
    private var hiddenCharacters = IndexSet()
    private var decorations: [Decoration] = []
    private var previews: [Int: Preview] = [:]
    private var blockPanels: [BlockPanel] = []
    private var panelPadding: [Int: CGFloat] = [:]
    private var headingEnds = IndexSet()
    private var spacedFoldEnds = IndexSet()
    private var zeroHeightLines = IndexSet()
    private var previewWidth: CGFloat = 0
    private var hasPreviews = false
    private var writingFont: EditorFont?
    private(set) var searchMatch: NSRange?
    private var searchColor: EditorColor?
    @MainActor private(set) lazy var images = MarkdownImages()
    @MainActor private(set) lazy var diagrams = MarkdownDiagrams()
    @MainActor weak var outline: HeadingOutline?
    /// Whether the element at the selection shows its Markdown source.
    var revealsSource = true

    private static let linkDestination = NSAttributedString.Key("FocusWriteLinkDestination")
    private static let highlightBackground = NSAttributedString.Key("FocusWriteHighlightBackground")
    private static let headingGutterWidth: CGFloat = 30
    private static let quoteInset: CGFloat = 15

    var previewWidthChanged: Bool {
        hasPreviews && previewWidth != currentColumnWidth
    }

    func isInsideCodeBlock(_ selection: NSRange) -> Bool {
        document.elements.contains { element in
            element.style == .codeBlock && element.showsSource(at: selection)
        }
    }

    func returnEdit(at selection: NSRange) -> MarkdownDocument.ReturnEdit? {
        guard let text = textStorage?.string else { return nil }
        let current = source == text ? document : MarkdownDocument(text)
        return current.returnEdit(in: text, at: selection)
    }

    func fenceInsertion(at selection: NSRange) -> MarkdownDocument.FenceInsertion? {
        guard let text = textStorage?.string else { return nil }
        let current = source == text ? document : MarkdownDocument(text)
        return current.fenceInsertion(in: text, at: selection)
    }

    func shortcutEdit(_ shortcut: WritingShortcut, at selection: NSRange) -> MarkdownDocument.ShortcutEdit? {
        guard let text = textStorage?.string else { return nil }
        let current = source == text ? document : MarkdownDocument(text)
        return current.shortcutEdit(shortcut, in: text, at: selection)
    }

    func adjacentHeading(to location: Int, forward: Bool) -> Int? {
        guard let storage = textStorage, location <= storage.length else { return nil }
        let line = (storage.string as NSString).lineRange(for: NSRange(location: location, length: 0)).location
        let candidates = headings.filter { !$0.title.isEmpty && !foldedCharacters.contains($0.id) }
        return (forward ? candidates.first { $0.id > line } : candidates.last { $0.id < line })?.location
    }

    func headingToFold(at location: Int, collapsed: Bool) -> Int? {
        guard let heading = headings.last(where: { $0.id <= location && !foldedCharacters.contains($0.id) }),
              heading.canFold, collapsedFoldIDs.contains(heading.id) != collapsed else { return nil }
        return heading.id
    }

    @discardableResult
    func setSearchMatch(_ range: NSRange?) -> Bool {
        guard searchMatch != range else { return false }
        let previous = searchMatch
        searchMatch = range
        if let storage = textStorage {
            for match in [previous, range].compactMap({ $0 }) where NSMaxRange(match) <= storage.length {
                invalidateDisplay(forCharacterRange: match)
            }
        }
        return true
    }

    func selectionOutsideFold(_ id: Int, selection: NSRange) -> NSRange? {
        guard !collapsedFoldIDs.contains(id), let heading = folds[id],
              touchesFold(selection, section: heading.section) else { return nil }
        return NSRange(location: heading.location, length: 0)
    }

    func toggleHeadingFold(_ id: Int) -> Bool {
        guard folds[id] != nil else { return false }
        let collapsed = collapsedFoldIDs.remove(id) == nil
        if collapsed { collapsedFoldIDs.insert(id) }
        foldOverrides[id] = collapsed
        return true
    }

    func viewportAnchor(at y: CGFloat) -> ViewportAnchor {
        guard let container = textContainers.first, numberOfGlyphs > 0 else { return .offset(y) }
        let point = CGPoint(x: 0, y: max(0, y))
        let glyph = min(glyphIndex(for: point, in: container), numberOfGlyphs - 1)
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return .line(location: characterIndexForGlyph(at: glyph), offset: y - line.minY)
    }

    /// Keeps the line with `character` where it is relative to `top`, or nil if the line isn't between `top` and `bottom`.
    func viewportAnchor(character: Int, top: CGFloat, bottom: CGFloat) -> ViewportAnchor? {
        guard numberOfGlyphs > 0, let length = textStorage?.length, length > 0 else { return nil }
        let location = min(character, length - 1)
        guard !foldedCharacters.contains(location) else { return nil }
        let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: location), effectiveRange: nil)
        guard line.maxY > top, line.minY < bottom else { return nil }
        return .line(location: location, offset: top - line.minY)
    }

    func viewportTop(for anchor: ViewportAnchor) -> CGFloat {
        switch anchor {
        case .offset(let y):
            return y
        case .line(let location, let offset):
            // If the visible line was folded away, start at the outermost heading that hides it.
            let fold = foldedCharacters.contains(location) ? collapsedFold(at: location) : nil
            let glyph = glyphIndexForCharacter(at: fold?.location ?? location)
            let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            return line.minY + (fold == nil ? offset : 0)
        }
    }

    func expandFolds(touching range: NSRange) -> Bool {
        let overlaps = collapsedFoldIDs.filter { id in
            guard let heading = folds[id] else { return false }
            return touchesFold(range, section: heading.section)
        }
        collapsedFoldIDs.subtract(overlaps)
        for id in overlaps { foldOverrides[id] = false }
        return !overlaps.isEmpty
    }

    private func collapsedFold(at location: Int) -> MarkdownDocument.Fold? {
        let range = NSRange(location: location, length: 0)
        return collapsedFoldIDs.compactMap { folds[$0] }.filter { touchesFold(range, section: $0.section) }.min { $0.id < $1.id }
    }

    private func touchesFold(_ range: NSRange, section: NSRange) -> Bool {
        if range.length > 0 { return NSIntersectionRange(range, section).length > 0 }
        return NSLocationInRange(range.location, section) ||
            (range.location == NSMaxRange(section) && range.location == textStorage?.length)
    }

    private func remapFolds(from oldSource: String, to newSource: String) {
        guard !foldOverrides.isEmpty else { return }
        let change = MarkdownDocument.SourceChange(from: oldSource, to: newSource)
        foldOverrides = Dictionary(uniqueKeysWithValues: foldOverrides.compactMap { location, collapsed in
            change.remap(location).map { ($0, collapsed) }
        })
    }

    private var currentColumnWidth: CGFloat {
        max(1, textContainers.first?.size.width ?? 0)
    }

    private var listMarkerScale: CGFloat { (writingFont?.pointSize ?? 16) / 16 }

    override init() {
        super.init()
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    static func paragraphStyle(indent: CGFloat = 0, direction: NSWritingDirection = .leftToRight) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = direction
        style.alignment = direction == .rightToLeft ? .right : .left
        style.lineSpacing = 5
        style.firstLineHeadIndent = indent
        style.headIndent = indent
        return style
    }

    private static func codeParagraphStyle() -> NSMutableParagraphStyle {
        let style = paragraphStyle(indent: 12)
        style.lineSpacing = 4
        style.tailIndent = -12
        return style
    }

    func typingFormat(at location: Int) -> WritingParagraphs.Format {
        guard let text = textStorage?.string, let paragraphs else { return WritingParagraphs.Format() }
        return paragraphs.format(at: location, in: text as NSString)
    }

    @MainActor @discardableResult
    func render(
        at selection: NSRange, font: EditorFont, headingFont: EditorFont? = nil, codeFont: EditorFont? = nil,
        palette: EditorPalette, dimsParagraphs: Bool, writingDirection: WritingDirection = .automatic, force: Bool = false
    ) -> Bool {
        guard let storage = textStorage else { return false }
        let text = storage.string
        let nsText = text as NSString
        let sourceChanged = source != text
        let directionChanged = self.writingDirection != writingDirection
        if sourceChanged {
            if let source { remapFolds(from: source, to: text) }
            source = text
            document = MarkdownDocument(text)
            diagrams.retainPreviews(for: Set(document.elements.compactMap {
                if case .mermaid(let source)? = $0.preview { return source }
                return nil
            }))
            headings = document.headings(in: text)
            let headingFolds = headings.filter(\.canFold).map {
                MarkdownDocument.Fold(id: $0.id, location: $0.location, section: $0.section)
            }
            folds = Dictionary(uniqueKeysWithValues: (headingFolds + document.detailsFolds).map { ($0.id, $0) })
            foldOverrides = foldOverrides.filter { folds[$0.key] != nil }
            collapsedFoldIDs = Set(folds.values.filter { foldOverrides[$0.id] ?? $0.initiallyCollapsed }.map(\.id))
            hasPreviews = document.elements.contains { $0.preview != nil }
        }
        if sourceChanged || directionChanged {
            self.writingDirection = writingDirection
            paragraphs = WritingParagraphs(source: text, document: document, direction: writingDirection)
        }
        guard let paragraphs else { return false }

        let full = NSRange(location: 0, length: storage.length)
        let caret = min(selection.location, storage.length)
        let range = NSRange(location: caret, length: min(selection.length, storage.length - caret))
        let expanded = revealsSource && expandFolds(touching: range)
        let visible = revealsSource ? Set(document.elements.indices.filter { document.elements[$0].showsSource(at: range) }) : []
        let focus = dimsParagraphs ? Self.paragraph(in: nsText, at: caret) : nil
        guard sourceChanged || directionChanged || expanded || force || previewWidthChanged || visible != revealed || focus != activeParagraph else {
            return false
        }
        if sourceChanged, let outline {
            DispatchQueue.main.async { [weak self, weak outline] in
                guard let self, self.source == text else { return }
                outline?.update(self.headings, source: text)
            }
        }

        foldedCharacters = IndexSet()
        for id in collapsedFoldIDs {
            if let section = folds[id]?.section {
                foldedCharacters.insert(integersIn: section.location..<NSMaxRange(section))
            }
        }

        writingFont = font
        searchColor = palette.accentColor.withAlphaComponent(0.27)
        previewWidth = currentColumnWidth
        revealed = visible
        activeParagraph = focus
        decorations = []
        blockPanels = []
        panelPadding = [:]
        var newZeroHeightLines = IndexSet()
        for quote in document.quoteBlocks.sorted(by: { $0.depth < $1.depth }) where !foldedCharacters.contains(quote.source.location) {
            let dimmed = focus.map { NSIntersectionRange($0, quote.source).length == 0 } ?? false
            let accent = quote.callout.map(palette.calloutColor) ?? palette.accentColor
            let fill = quote.callout == nil
                ? palette.raisedColor.withAlphaComponent(dimmed ? 0.25 : 0.52)
                : accent.withAlphaComponent(dimmed ? 0.05 : 0.11)
            addPanel(BlockPanel(
                range: quote.source, color: fill, rail: accent.withAlphaComponent(dimmed ? 0.28 : 0.82), topPadding: 7,
                rightToLeft: paragraphs.format(at: quote.source.location, in: nsText).isRightToLeft, depth: quote.depth
            ))
        }
        let fonts = EditorFonts(body: font, heading: headingFont, code: codeFont)
        let persianFonts = paragraphs.paragraphs.contains { $0.format.usesPersianFont } ? fonts.withPersianMonospace : fonts
        var concealed = foldedCharacters
        var newPreviews: [Int: Preview] = [:]

        let previousAttributes = NSAttributedString(attributedString: storage)
        storage.beginEditing()
        storage.setAttributes([
            .font: font,
            .foregroundColor: focus == nil ? palette.inkColor : palette.dimmedInk,
            .paragraphStyle: Self.paragraphStyle()
        ], range: full)
        for paragraph in paragraphs.paragraphs {
            let format = paragraph.format
            if format.isRightToLeft {
                storage.addAttribute(.paragraphStyle, value: Self.paragraphStyle(direction: format.direction), range: paragraph.range)
            }
            if format.isCode || format.usesPersianFont {
                let family = format.usesPersianFont ? persianFonts : fonts
                storage.addAttribute(.font, value: format.isCode ? family.code : family.body, range: paragraph.range)
            }
        }
        if let focus, focus.length > 0 {
            storage.addAttribute(.foregroundColor, value: palette.inkColor, range: focus)
        }

        for (index, element) in document.elements.enumerated() where !foldedCharacters.contains(element.source.location) {
            let raw = visible.contains(index)
            guard (element.visibility != .source || raw) && (element.visibility != .preview || !raw) else { continue }
            if case .delimiter(0)? = element.style, !raw, let content = element.content {
                newZeroHeightLines.insert(content.location)
            }
            let position = element.content?.location ?? element.source.location
            let isDimmed = focus.map { !NSLocationInRange(position, $0) } ?? false
            let format = paragraphs.format(at: position, in: nsText)
            let elementFonts = format.usesPersianFont ? persianFonts : fonts
            if let content = element.content, content.length > 0, let style = element.style {
                let styledRange = style == .highlight && raw ? element.source : content
                apply(style, to: styledRange, in: storage, fonts: elementFonts, palette: palette,
                      raw: raw, dimmed: isDimmed, direction: format.direction)
            }
            if element.isCompletedTask, let content = element.content {
                storage.addAttribute(.foregroundColor, value: palette.completedTaskInk(dimmed: isDimmed), range: content)
            }
            if let destination = element.destination, let content = element.content {
                storage.addAttribute(Self.linkDestination, value: destination, range: content)
            }
            if element.style == .codeBlock {
                addPanel(BlockPanel(
                    range: element.source, color: palette.raisedColor.withAlphaComponent(isDimmed && !raw ? 0.48 : 0.9),
                    topPadding: 6
                ))
            }
            if raw {
                for syntax in element.syntax {
                    storage.addAttribute(.foregroundColor, value: isDimmed ? palette.dimmedInk : palette.secondaryColor, range: syntax)
                }
            } else {
                let prefix = element.syntax.first
                let anchor = prefix?.location
                let needsLineAnchor: Bool
                switch (element.marker, element.style) {
                case (_, .quote?):
                    needsLineAnchor = true
                case (_?, .list?):
                    needsLineAnchor = prefix.map { NSMaxRange($0) == NSMaxRange(element.source) } ?? false
                default:
                    needsLineAnchor = false
                }
                let retainsAnchor: Bool
                switch (element.marker, element.style) {
                case (.rule?, _), (_, .codeFence?):
                    retainsAnchor = true
                default:
                    retainsAnchor = needsLineAnchor || element.preview != nil
                }
                if let preview = element.preview, let anchor {
                    let content = makePreview(preview, fonts: elementFonts, palette: palette, dimmed: isDimmed,
                                              rightToLeft: format.isRightToLeft)
                    newPreviews[anchor] = Preview(content: content, isBlock: preview.isBlock)
                    if preview.isBlock, let range = element.content {
                        let style = NSMutableParagraphStyle()
                        style.baseWritingDirection = format.direction
                        style.alignment = format.isRightToLeft ? .right : .left
                        style.minimumLineHeight = ceil(content.size.height)
                        storage.addAttribute(.paragraphStyle, value: style, range: range)
                    }
                } else if needsLineAnchor, let anchor {
                    // A zero-width glyph lets an empty row use the text baseline instead of the newline.
                    newPreviews[anchor] = Preview(content: .lineAnchor(font: elementFonts.body), isBlock: false)
                }
                for syntax in element.syntax {
                    var start = syntax.location
                    if syntax.length > 0, retainsAnchor, start == anchor {
                        storage.addAttribute(.foregroundColor, value: EditorColor.clear, range: NSRange(location: start, length: 1))
                        start += 1
                    }
                    concealed.insert(integersIn: start..<NSMaxRange(syntax))
                }
            }
            if let marker = element.marker {
                let color = isDimmed ? palette.dimmedInk : palette.accentColor
                switch marker {
                case .heading:
                    decorations.append(Decoration(marker: marker, position: element.source.location, indent: 0, color: color,
                                                  foldID: element.source.location, rightToLeft: format.isRightToLeft))
                case .disclosure(let id):
                    decorations.append(Decoration(marker: marker, position: element.source.location, indent: 0, color: color,
                                                  foldID: id, rightToLeft: format.isRightToLeft))
                default:
                    if !raw {
                        let indent: CGFloat
                        if case let .list(value, depth) = element.style {
                            indent = value * listMarkerScale + Self.quoteInset * CGFloat(depth)
                        } else {
                            indent = 0
                        }
                        decorations.append(Decoration(marker: marker, position: element.source.location, indent: indent,
                                                      color: color, rightToLeft: format.isRightToLeft))
                    }
                }
            }
        }

        var newHeadingEnds = IndexSet()
        var newSpacedFoldEnds = IndexSet()
        for heading in headings where !foldedCharacters.contains(heading.id) {
            // Setext headings end on the underline row, so the gap follows both source lines.
            let end = heading.section.location
            var contentEnd = end
            nsText.getLineStart(nil, end: nil, contentsEnd: &contentEnd, for: NSRange(location: end - 1, length: 0))
            let nextHeading = NSMaxRange(heading.section)
            let foldedBeforeHeading = collapsedFoldIDs.contains(heading.id) && nextHeading < full.length &&
                !foldedCharacters.contains(nextHeading)
            newHeadingEnds.insert(integersIn: contentEnd..<end)
            if foldedBeforeHeading {
                newSpacedFoldEnds.insert(integersIn: contentEnd..<end)
            }
        }

        // TextKit can associate a suppressed prefix with the preceding line fragment.
        // Anchor decorations to the first drawable character on their own line.
        decorations = decorations.compactMap { decoration in
            var positioned = decoration
            while positioned.position < full.length, concealed.contains(positioned.position) {
                positioned.position += 1
            }
            return positioned.position < full.length ? positioned : nil
        }

        var changed = concealed.symmetricDifference(hiddenCharacters)
        changed.formUnion(zeroHeightLines.symmetricDifference(newZeroHeightLines))
        changed.formUnion(headingEnds.symmetricDifference(newHeadingEnds))
        changed.formUnion(spacedFoldEnds.symmetricDifference(newSpacedFoldEnds))
        headingEnds = newHeadingEnds
        spacedFoldEnds = newSpacedFoldEnds
        zeroHeightLines = newZeroHeightLines
        // Inline previews use a control glyph. Rebuild that glyph when its preview is added, removed, or resized.
        for position in Set(previews.keys).union(newPreviews.keys) {
            let before = previews[position]
            let after = newPreviews[position]
            if before?.isBlock != after?.isBlock || before?.content.size != after?.content.size ||
                before?.content.baseline != after?.content.baseline {
                changed.insert(position)
            }
        }
        previews = newPreviews
        hiddenCharacters = concealed
        #if os(macOS)
        // Resolve fallback fonts before TextKit can reuse glyphs from the previous edit.
        storage.fixFontAttribute(in: full)
        #endif
        // A Setext underline can change the font of an earlier line, outside the typed range.
        storage.enumerateAttribute(.font, in: full) { font, range, _ in
            previousAttributes.enumerateAttribute(.font, in: range) { previousFont, previousRange, _ in
                if font as? EditorFont != previousFont as? EditorFont {
                    changed.insert(integersIn: previousRange.lowerBound..<previousRange.upperBound)
                }
            }
        }
        storage.endEditing()
        if let first = changed.first, let last = changed.last, first < full.length {
            let affected = NSRange(location: first, length: min(full.length, last + 1) - first)
            invalidateGlyphs(forCharacterRange: affected, changeInLength: 0, actualCharacterRange: nil)
            invalidateLayout(forCharacterRange: affected, actualCharacterRange: nil)
        }
        return true
    }

    func link(at position: Int) -> MarkdownLink? {
        guard let storage = textStorage, position >= 0, position < storage.length,
              let address = storage.attribute(Self.linkDestination, at: position, effectiveRange: nil) as? String else { return nil }
        return MarkdownLink(address)
    }

    func headingLocation(for fragment: String) -> Int? { MarkdownLink.headingLocation(fragment, in: headings) }

    private func addPanel(_ panel: BlockPanel) {
        blockPanels.append(panel)
        let start = panel.range.location
        panelPadding[start] = max(panelPadding[start] ?? 0, panel.topPadding)
    }

    @MainActor private func makePreview(
        _ preview: MarkdownDocument.Preview, fonts: EditorFonts, palette: EditorPalette, dimmed: Bool, rightToLeft: Bool
    ) -> MarkdownPreview {
        let font = fonts.body
        switch preview {
        case .table(let row):
            return .table(row, width: previewWidth, fonts: fonts, palette: palette, dimmed: dimmed)
        case .image(let alt, let destination, let block):
            return .image(images.preview(for: destination), alt: alt, block: block, width: previewWidth,
                          font: font, palette: palette, dimmed: dimmed)
        case .math(let formula, let block):
            let color: EditorColor
            if dimmed {
                color = palette.dimmedInk
            } else if case .superscriptLabel = formula {
                color = palette.accentColor
            } else {
                color = palette.inkColor
            }
            return .math(formula, block: block, width: previewWidth, font: font, color: color)
        case .callout(let kind, let usesDefaultTitle):
            return .callout(kind, usesDefaultTitle: usesDefaultTitle,
                            font: Self.styledFont(font, bold: true, italic: false),
                            color: dimmed ? palette.dimmedInk : palette.calloutColor(kind), rightToLeft: rightToLeft)
        case .metadata(let fields):
            return .metadata(fields, width: previewWidth, font: font, palette: palette, dimmed: dimmed, rightToLeft: rightToLeft)
        case .mermaid(let source):
            return .diagram(diagrams.preview(for: source, dark: palette.light.paper < 0x808080), width: previewWidth,
                            font: font, palette: palette, dimmed: dimmed)
        }
    }

    private func apply(
        _ style: MarkdownDocument.Style, to range: NSRange, in storage: NSTextStorage,
        fonts: EditorFonts, palette: EditorPalette, raw: Bool, dimmed: Bool, direction: NSWritingDirection
    ) {
        let font = fonts.body
        switch style {
        case .heading(let level):
            let scale: [CGFloat] = [1.50, 1.32, 1.19, 1.11, 1.05, 1]
            let size = (fonts.heading.pointSize * scale[level - 1] / scale[0]).rounded()
            let sized = EditorFonts.resize(fonts.heading, to: size)
            storage.addAttribute(.font, value: sized, range: range)
        case .bold, .italic, .boldItalic:
            var fonts: [(EditorFont, NSRange)] = []
            storage.enumerateAttribute(.font, in: range) { value, run, _ in
                let base = value as? EditorFont ?? font
                let bold = style != .italic
                let italic = style != .bold
                fonts.append((Self.styledFont(base, bold: bold, italic: italic), run))
            }
            for (font, run) in fonts {
                storage.addAttribute(.font, value: font, range: run)
            }
        case .strike:
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .highlight:
            storage.addAttribute(Self.highlightBackground, value: palette.accentColor.withAlphaComponent(dimmed ? 0.10 : 0.24),
                                 range: range)
        case .script(let superscript):
            var runs: [(EditorFont, NSRange)] = []
            storage.enumerateAttribute(.font, in: range) { value, run, _ in
                runs.append((value as? EditorFont ?? font, run))
            }
            for (base, run) in runs {
                storage.addAttributes([
                    .font: EditorFonts.resize(base, to: (base.pointSize * 0.74).rounded()),
                    .baselineOffset: base.pointSize * (superscript ? 0.31 : -0.17)
                ], range: run)
            }
        case .definitionTerm:
            storage.addAttribute(.font, value: Self.styledFont(font, bold: true, italic: false), range: range)
        case .definitionBody:
            if !raw {
                storage.addAttribute(.paragraphStyle, value: Self.paragraphStyle(indent: 22, direction: direction), range: range)
            }
        case .link:
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            if !dimmed {
                storage.addAttribute(.foregroundColor, value: palette.accentColor, range: range)
            }
        case .code:
            storage.addAttribute(.font, value: EditorFonts.resize(fonts.code, to: font.pointSize), range: range)
            if !dimmed {
                storage.addAttribute(.backgroundColor, value: palette.raisedColor.withAlphaComponent(0.65), range: range)
            }
        case .codeBlock:
            storage.addAttribute(.paragraphStyle, value: Self.codeParagraphStyle(), range: range)
        case .codeFence(let isOpening):
            let paragraph = Self.codeParagraphStyle()
            if isOpening && !raw { paragraph.alignment = .right }
            let labelFont = EditorFonts.resize(fonts.code, to: (fonts.code.pointSize * 0.78).rounded())
            storage.addAttributes([
                .paragraphStyle: paragraph, .font: labelFont,
                .foregroundColor: dimmed ? palette.dimmedInk : palette.secondaryColor
            ], range: range)
        case .codeToken(let token):
            guard !dimmed else { return }
            let color: EditorColor
            switch token {
            case .keyword: color = palette.accentColor
            case .string: color = palette.codeStringColor
            case .comment: color = palette.secondaryColor
            case .number: color = palette.codeNumberColor
            }
            storage.addAttribute(.foregroundColor, value: color, range: range)
        case .quote(let callout, let depth):
            let paragraph = Self.paragraphStyle(indent: Self.quoteInset * CGFloat(depth), direction: direction)
            paragraph.tailIndent = -14
            if let callout {
                if !raw { paragraph.headIndent += MarkdownPreview.calloutIconAdvance(for: font) }
                storage.addAttribute(.font, value: Self.styledFont(font, bold: true, italic: false), range: range)
                if !dimmed { storage.addAttribute(.foregroundColor, value: palette.calloutColor(callout), range: range) }
            } else if !dimmed {
                storage.addAttribute(.foregroundColor, value: palette.secondaryColor, range: range)
            }
            storage.addAttribute(.paragraphStyle, value: paragraph, range: range)
        case .list(let indent, let depth):
            if !raw {
                let style = Self.paragraphStyle(indent: indent * listMarkerScale + Self.quoteInset * CGFloat(depth), direction: direction)
                if depth > 0 { style.tailIndent = -14 }
                storage.addAttribute(.paragraphStyle, value: style, range: range)
            }
        case .delimiter(let height):
            if !raw {
                let spacing = Self.paragraphStyle(direction: direction)
                spacing.lineSpacing = 0
                spacing.minimumLineHeight = height
                spacing.maximumLineHeight = height
                storage.addAttribute(.paragraphStyle, value: spacing, range: range)
            }
        }
    }

    static func styledFont(_ font: EditorFont, bold: Bool, italic: Bool) -> EditorFont {
        #if os(macOS)
        var traits: NSFontTraitMask = []
        if bold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }
        return NSFontManager.shared.convert(font, toHaveTrait: traits)
        #else
        var traits = font.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
        #endif
    }

    private static func paragraph(in text: NSString, at caret: Int) -> NSRange {
        if caret == text.length, caret > 0,
           let last = UnicodeScalar(text.character(at: caret - 1)),
           CharacterSet.newlines.contains(last) {
            return NSRange(location: caret, length: 0)
        }
        return text.paragraphRange(for: NSRange(location: caret, length: 0))
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<GlyphProperty>, characterIndexes: UnsafePointer<Int>,
        font: EditorFont, forGlyphRange range: NSRange
    ) -> Int {
        guard !hiddenCharacters.isEmpty || !previews.isEmpty else { return 0 }
        let indexes = UnsafeBufferPointer(start: characterIndexes, count: range.length)
        guard indexes.contains(where: { hiddenCharacters.contains($0) || inlinePreview(at: $0) != nil }) else {
            return 0
        }

        var adjusted = Array(UnsafeBufferPointer(start: properties, count: range.length))
        for index in indexes.indices {
            let position = indexes[index]
            if hiddenCharacters.contains(position) {
                adjusted[index].insert(.null)
            } else if inlinePreview(at: position) != nil {
                adjusted[index] = .controlCharacter
            }
        }
        adjusted.withUnsafeBufferPointer { buffer in
            setGlyphs(glyphs, properties: buffer.baseAddress!, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        }
        return range.length
    }

    private func inlinePreview(at position: Int) -> MarkdownPreview? {
        guard let preview = previews[position], !preview.isBlock else { return nil }
        return preview.content
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<CGRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange
    ) -> Bool {
        guard glyphRange.length > 0, !panelPadding.isEmpty || !foldedCharacters.isEmpty ||
                !zeroHeightLines.isEmpty || !headingEnds.isEmpty else { return false }
        let start = characterIndexForGlyph(at: glyphRange.location)
        let last = characterIndexForGlyph(at: NSMaxRange(glyphRange) - 1)
        if zeroHeightLines.contains(start) || (foldedCharacters.contains(start) && foldedCharacters.contains(last)) {
            lineFragmentRect.pointee.size.height = 0
            lineFragmentUsedRect.pointee.size.height = 0
            baselineOffset.pointee = 0
            return true
        }
        let padding = panelPadding[start] ?? 0
        var spacing: CGFloat = 0
        // The last glyph can be part of a hidden section after the heading's line break.
        if let end = headingEnds.integerGreaterThanOrEqualTo(start), end <= last {
            spacing = spacedFoldEnds.contains(end) ? 15 : 5
        }
        guard padding > 0 || spacing > 0 else { return false }
        // Keep the padding inside the panel, including when a block starts the document.
        lineFragmentRect.pointee.size.height += padding + spacing
        lineFragmentUsedRect.pointee.size.height += padding
        baselineOffset.pointee += padding
        return true
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldUse action: ControlCharacterAction,
        forControlCharacterAt characterIndex: Int
    ) -> ControlCharacterAction {
        inlinePreview(at: characterIndex) == nil ? action : .whitespace
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, boundingBoxForControlGlyphAt glyphIndex: Int,
        for textContainer: NSTextContainer, proposedLineFragment: CGRect,
        glyphPosition: CGPoint, characterIndex: Int
    ) -> CGRect {
        guard let preview = inlinePreview(at: characterIndex) else { return .zero }
        return CGRect(x: 0, y: -preview.baseline, width: preview.size.width, height: preview.size.height)
    }

    #if os(macOS)
    override func characterIndex(
        for point: NSPoint, in container: NSTextContainer,
        fractionOfDistanceBetweenInsertionPoints fraction: UnsafeMutablePointer<CGFloat>?
    ) -> Int {
        let nativeIndex = super.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: fraction)
        guard !hiddenCharacters.isEmpty, let storage = textStorage else { return nativeIndex }

        if foldedCharacters.contains(nativeIndex) || (nativeIndex == storage.length && foldedCharacters.last == nativeIndex - 1),
           let fold = collapsedFold(at: nativeIndex) {
            fraction?.pointee = 0
            return fold.location
        }

        let glyph = glyphIndex(for: point, in: container)
        if isValidGlyphIndex(glyph), propertyForGlyph(at: glyph).intersection([.null, .controlCharacter]).isEmpty {
            let glyphRange = NSRange(location: glyph, length: 1)
            let character = characterIndexForGlyph(at: glyph)
            let composed = (storage.string as NSString).rangeOfComposedCharacterSequence(at: character)
            if composed.length == 1, hiddenCharacters.contains(NSMaxRange(composed)) {
                let bounds = boundingRect(forGlyphRange: glyphRange, in: container)
                if bounds.width > 0, bounds.contains(point) {
                    // Concealed syntax can split the preceding glyph's hit area into several insertion points.
                    // Use the visible character's whole advance when choosing which side receives the caret.
                    var bidiLevel: UInt8 = 0
                    getGlyphs(in: glyphRange, glyphs: nil, properties: nil, characterIndexes: nil, bidiLevels: &bidiLevel)
                    let offset = (point.x - bounds.minX) / bounds.width
                    fraction?.pointee = bidiLevel.isMultiple(of: 2) ? offset : 1 - offset
                    return composed.location
                }
            }
        }

        if hiddenCharacters.contains(nativeIndex),
           let concealed = hiddenCharacters.rangeView.first(where: { $0.contains(nativeIndex) }) {
            fraction?.pointee = 0
            return concealed.upperBound
        }
        return nativeIndex
    }

    override func glyphIndex(
        for point: NSPoint, in container: NSTextContainer,
        fractionOfDistanceThroughGlyph fraction: UnsafeMutablePointer<CGFloat>?
    ) -> Int {
        let glyph = super.glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: fraction)
        guard let fraction, fraction.pointee > 0, !hiddenCharacters.isEmpty, let text = textStorage?.string as NSString?,
              isValidGlyphIndex(glyph) else { return glyph }
        let character = characterIndexForGlyph(at: glyph)
        guard character < text.length, !hiddenCharacters.contains(character),
              let scalar = UnicodeScalar(text.character(at: character)), CharacterSet.newlines.contains(scalar) else { return glyph }
        var line = NSRange()
        lineFragmentRect(forGlyphAt: glyph, effectiveRange: &line)
        guard glyph < NSMaxRange(line) - 1 else { return glyph }
        // Concealed syntax that starts the next line is laid out after this line break, so AppKit doesn't treat the
        // break as the end of the line. Moving up or down would then put the caret after it, on the next line.
        fraction.pointee = 0
        return glyph
    }
    #endif

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        if glyphsToShow.length > 0, !blockPanels.isEmpty, let context = graphicsContext, let storage = textStorage {
            let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            for panel in blockPanels where NSIntersectionRange(panel.range, characters).length > 0 {
                let last = min(storage.length, NSMaxRange(panel.range)) - 1
                guard last >= panel.range.location else { continue }
                let firstGlyph = glyphIndexForCharacter(at: panel.range.location)
                let lastGlyph = glyphIndexForCharacter(at: last)
                let top = lineFragmentRect(forGlyphAt: firstGlyph, effectiveRange: nil).minY
                let bottom = lineFragmentRect(forGlyphAt: lastGlyph, effectiveRange: nil).maxY
                let width = textContainer(forGlyphAt: firstGlyph, effectiveRange: nil)?.size.width ?? 0
                let inset = Self.quoteInset * CGFloat(panel.depth - 1)
                let box = CGRect(x: origin.x + (panel.rightToLeft ? 0 : inset), y: origin.y + top,
                                 width: max(0, width - inset), height: bottom - top)
                guard !box.isEmpty else { continue }
                context.saveGState()
                context.addPath(CGPath(roundedRect: box, cornerWidth: 6, cornerHeight: 6, transform: nil))
                context.clip()
                context.setFillColor(panel.color.cgColor)
                context.fill(box)
                if let rail = panel.rail {
                    context.setFillColor(rail.cgColor)
                    let railX = panel.rightToLeft ? box.maxX - 3 : box.minX
                    context.fill(CGRect(x: railX, y: box.minY, width: 3, height: box.height))
                }
                context.restoreGState()
            }
        }
        drawHighlights(for: glyphsToShow, at: origin)
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        if let match = searchMatch, let storage = textStorage, NSMaxRange(match) <= storage.length,
           let context = graphicsContext, let container = textContainers.first, let color = searchColor {
            let glyphs = NSIntersectionRange(glyphsToShow, glyphRange(forCharacterRange: match, actualCharacterRange: nil))
            if glyphs.length > 0 {
                context.saveGState()
                context.setFillColor(color.cgColor)
                enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                        in: container) { rect, _ in
                    context.fill(rect.offsetBy(dx: origin.x, dy: origin.y))
                }
                context.restoreGState()
            }
        }
    }

    private func drawHighlights(for glyphsToShow: NSRange, at origin: CGPoint) {
        guard glyphsToShow.length > 0, let storage = textStorage, let context = graphicsContext else { return }
        let visible = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let documentRange = NSRange(location: 0, length: storage.length)
        let padding: CGFloat = 2
        context.saveGState()
        defer { context.restoreGState() }
        storage.enumerateAttribute(Self.highlightBackground, in: visible) { value, partialRange, _ in
            guard let color = value as? EditorColor else { return }
            var range = partialRange
            _ = storage.attribute(Self.highlightBackground, at: partialRange.location, longestEffectiveRange: &range, in: documentRange)
            let highlightGlyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let visibleHighlight = NSIntersectionRange(highlightGlyphs, glyphsToShow)
            guard visibleHighlight.length > 0 else { return }
            context.setFillColor(color.cgColor)
            enumerateLineFragments(forGlyphRange: visibleHighlight) { [self] line, _, container, lineGlyphs, _ in
                let glyphs = NSIntersectionRange(highlightGlyphs, lineGlyphs)
                let characters = NSIntersectionRange(range, characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
                let end = NSMaxRange(characters)
                let concealed = hiddenCharacters.rangeView(of: characters.location..<end)
                let text = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: characters))
                // Concealed Markdown contributes neither ink nor height to the highlight.
                for hidden in concealed.reversed() {
                    text.deleteCharacters(in: NSRange(location: hidden.lowerBound - characters.location, length: hidden.count))
                }
                guard text.length > 0 else { return }
                let textLine = CTLineCreateWithAttributedString(text)
                let ink = CTLineGetBoundsWithOptions(textLine, .useGlyphPathBounds)
                guard !ink.isEmpty else { return }
                let first: Int
                if let hidden = concealed.first, hidden.lowerBound == characters.location {
                    first = hidden.upperBound
                } else {
                    first = characters.location
                }
                let baseline = line.minY + location(forGlyphAt: glyphIndexForCharacter(at: first)).y
                enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                        in: container) { rect, _ in
                    guard rect.width > 0 else { return }
                    let left = max(0, rect.minX - padding)
                    let right = min(container.size.width, rect.maxX + padding)
                    guard right > left else { return }
                    let box = CGRect(x: origin.x + left, y: origin.y + baseline - ink.maxY - padding,
                                     width: right - left, height: ink.height + 2 * padding)
                    context.addPath(CGPath(roundedRect: box, cornerWidth: 3, cornerHeight: 3, transform: nil))
                    context.fillPath()
                }
            }
        }
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard glyphsToShow.length > 0, !decorations.isEmpty || !previews.isEmpty else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)

        if let context = graphicsContext {
            for (position, preview) in previews where NSLocationInRange(position, characters) {
                let glyph = glyphIndexForCharacter(at: position)
                let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let rectangle: CGRect
                if preview.isBlock {
                    rectangle = CGRect(x: origin.x, y: origin.y + line.minY, width: preview.content.size.width,
                                       height: preview.content.size.height)
                } else {
                    let location = location(forGlyphAt: glyph)
                    rectangle = CGRect(
                        x: origin.x + line.minX + location.x,
                        y: origin.y + line.minY + location.y - preview.content.baseline,
                        width: preview.content.size.width, height: preview.content.size.height
                    )
                }
                preview.content.draw(context, rectangle)
            }
        }
        for decoration in decorations where NSLocationInRange(decoration.position, characters) {
            let glyph = glyphIndexForCharacter(at: decoration.position)
            let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let midY = origin.y + line.midY
            let leadingX = origin.x + (decoration.rightToLeft ? currentColumnWidth : 0)
            let step: CGFloat = decoration.rightToLeft ? -1 : 1
            let color = decoration.color

            switch decoration.marker {
            case .heading, .disclosure:
                break
            case .bullet, .checkbox:
                let center = listMarkerCenter(decoration, glyph: glyph, line: line, origin: origin)
                drawListMarker(decoration.marker, at: center, color: color)
            case .number(let number):
                drawLabel(number, edge: leadingX + step * (decoration.indent - 6 * listMarkerScale),
                          midY: midY, color: color, size: 11 * listMarkerScale, alignsLeft: decoration.rightToLeft)
            case .footnote(let label):
                drawLabel("[\(label)]", edge: leadingX + step * (decoration.indent - 6 * listMarkerScale),
                          midY: midY, color: color, size: 11 * listMarkerScale, alignsLeft: decoration.rightToLeft)
            case .rule:
                let width = textContainer(forGlyphAt: glyph, effectiveRange: nil)?.size.width ?? line.width
                drawBar(CGRect(x: origin.x, y: midY, width: width, height: 1), color: color.withAlphaComponent(0.45))
            }
        }
    }

    func drawHeadingLabels(in rect: CGRect, at origin: CGPoint) {
        for decoration in visibleDecorations(in: rect, at: origin) where decoration.foldID != nil {
            let glyph = glyphIndexForCharacter(at: decoration.position)
            let line = lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
            let center = origin.y + line.midY
            let edge = origin.x + (decoration.rightToLeft ? currentColumnWidth : 0)
            let step: CGFloat = decoration.rightToLeft ? 1 : -1
            if case .heading(let level) = decoration.marker {
                drawLabel("H\(level)", edge: edge + step * 17, midY: center, color: decoration.color, size: 10,
                          alignsLeft: decoration.rightToLeft)
            }
            if let id = decoration.foldID, folds[id] != nil {
                drawFoldChevron(at: CGPoint(x: edge + step * 11, y: center), collapsed: collapsedFoldIDs.contains(id),
                                color: decoration.color, rightToLeft: decoration.rightToLeft)
            }
        }
    }

    func headingFold(at point: CGPoint, origin: CGPoint) -> Int? {
        let rightEdge = origin.x + currentColumnWidth
        let inLeftGutter = point.x >= origin.x - Self.headingGutterWidth && point.x < origin.x
        let inRightGutter = point.x >= rightEdge && point.x < rightEdge + Self.headingGutterWidth
        guard inLeftGutter || inRightGutter, !folds.isEmpty else { return nil }
        let query = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        return headingFoldRegions(in: query, at: origin).first { $0.rect.contains(point) }?.id
    }

    func headingFoldRegions(in rect: CGRect, at origin: CGPoint) -> [(id: Int, rect: CGRect)] {
        guard !rect.isEmpty, !folds.isEmpty else { return [] }
        return visibleDecorations(in: rect, at: origin).compactMap { decoration in
            guard let id = decoration.foldID, folds[id] != nil else { return nil }
            let line = lineFragmentUsedRect(forGlyphAt: glyphIndexForCharacter(at: decoration.position), effectiveRange: nil)
            let x = decoration.rightToLeft ? origin.x + currentColumnWidth : origin.x - Self.headingGutterWidth
            let region = CGRect(x: x, y: origin.y + line.minY, width: Self.headingGutterWidth, height: line.height).intersection(rect)
            return region.isEmpty ? nil : (id, region)
        }
    }

    func checkboxEdit(at point: CGPoint, origin: CGPoint, selection: NSRange) -> MarkdownDocument.ShortcutEdit? {
        let query = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        guard let hit = checkboxRegions(in: query, at: origin).first(where: { $0.rect.contains(point) }),
              textStorage?.string == source else { return nil }
        return hit.marker.checkboxEdit(preserving: selection)
    }

    func checkboxRegions(in rect: CGRect, at origin: CGPoint) -> [(marker: MarkdownDocument.Marker, rect: CGRect)] {
        visibleDecorations(in: rect, at: origin).compactMap { decoration in
            guard case .checkbox = decoration.marker else { return nil }
            let glyph = glyphIndexForCharacter(at: decoration.position)
            let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let center = listMarkerCenter(decoration, glyph: glyph, line: line, origin: origin)
            let hitArea = checkboxRect(at: center).insetBy(dx: -2, dy: -2)
            return hitArea.intersects(rect) ? (decoration.marker, hitArea) : nil
        }
    }

    private func visibleDecorations(in rect: CGRect, at origin: CGPoint) -> [Decoration] {
        guard !rect.isEmpty, let container = textContainers.first, !decorations.isEmpty else { return [] }
        let visible = CGRect(x: 0, y: rect.minY - origin.y, width: container.size.width, height: rect.height)
        let glyphs = glyphRange(forBoundingRect: visible, in: container)
        guard glyphs.length > 0 else { return [] }

        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return decorations.filter { NSLocationInRange($0.position, characters) }
    }

    private func drawFoldChevron(at point: CGPoint, collapsed: Bool, color: EditorColor, rightToLeft: Bool) {
        guard let context = graphicsContext else { return }
        let icon = collapsed ? (rightToLeft ? "chevron-left" : "chevron-right") : "chevron-down"
        Lucide.draw(icon, in: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12),
                    context: context, color: color.cgColor)
    }

    private func drawLabel(_ title: String, edge: CGFloat, midY: CGFloat, color: EditorColor, size: CGFloat, alignsLeft: Bool) {
        let label = NSAttributedString(string: title, attributes: [
            .font: EditorFont.monospacedSystemFont(ofSize: size, weight: .semibold),
            .foregroundColor: color
        ])
        let bounds = label.size()
        label.draw(at: CGPoint(x: alignsLeft ? edge : edge - bounds.width, y: midY - bounds.height / 2))
    }

    private var graphicsContext: CGContext? {
        #if os(macOS)
        NSGraphicsContext.current?.cgContext
        #else
        UIGraphicsGetCurrentContext()
        #endif
    }

    private func listMarkerCenter(_ decoration: Decoration, glyph: Int, line: CGRect, origin: CGPoint) -> CGPoint {
        let leadingX = origin.x + (decoration.rightToLeft ? currentColumnWidth : 0)
        let step: CGFloat = decoration.rightToLeft ? -1 : 1
        return CGPoint(
            x: leadingX + step * (decoration.indent - 12 * listMarkerScale),
            y: origin.y + line.minY + location(forGlyphAt: glyph).y - (writingFont?.capHeight ?? 11) / 2
        )
    }

    private func checkboxRect(at center: CGPoint) -> CGRect {
        let side = 14 * listMarkerScale
        return CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    private func drawListMarker(_ marker: MarkdownDocument.Marker, at center: CGPoint, color: EditorColor) {
        guard let context = graphicsContext else { return }
        let scale = listMarkerScale
        context.saveGState()
        defer { context.restoreGState() }

        switch marker {
        case .bullet:
            let radius = 2.5 * scale
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: CGRect(
                x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
            ))
        case .checkbox(let checked, _):
            Lucide.draw(checked ? "square-check" : "square", in: checkboxRect(at: center),
                        context: context, color: color.cgColor)
        default:
            break
        }
    }

    private func drawBar(_ rect: CGRect, color: EditorColor) {
        guard let context = graphicsContext else { return }
        context.saveGState()
        context.setFillColor(color.cgColor)
        context.fill(rect)
        context.restoreGState()
    }
}
