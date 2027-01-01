#if os(macOS)
import AppKit

final class EditorGutterView: NSView {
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
