#if os(iOS)
import UIKit

final class EditorGutterView: UIView {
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
