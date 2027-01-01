#if os(macOS)
import AppKit
import SwiftUI

struct MacNoteFindField: NSViewRepresentable {
    let finder: NoteFindSession
    let query: String
    let focusRequest: UUID
    let palette: EditorPalette

    func makeNSView(context: Context) -> SearchField {
        let field = SearchField(frame: .zero)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = "Find in Note"
        field.setAccessibilityLabel("Find in Note")
        field.cell?.usesSingleLineMode = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = field
        return field
    }

    func updateNSView(_ field: SearchField, context: Context) {
        field.finder = finder
        field.textColor = palette.inkColor
        if field.stringValue != query { field.stringValue = query }
        field.requestFocus(focusRequest)
    }

    final class SearchField: NSTextField, NSTextFieldDelegate {
        weak var finder: NoteFindSession?
        private var requestedFocus: UUID?
        private var appliedFocus: UUID?

        func requestFocus(_ id: UUID) {
            guard requestedFocus != id else { return }
            requestedFocus = id
            focusWhenAttached()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            focusWhenAttached()
        }

        private func focusWhenAttached() {
            guard window != nil, let id = requestedFocus, appliedFocus != id else { return }
            // SwiftUI can update the field before it enters the window's responder chain.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window, self.requestedFocus == id, self.appliedFocus != id,
                      self.finder?.isPresented == true, self.finder?.focusRequest == id else { return }
                if self.currentEditor() != nil || window.makeFirstResponder(self) {
                    self.appliedFocus = id
                }
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            finder?.query = stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                finder?.advance(forward: true)
            case #selector(NSResponder.cancelOperation(_:)):
                finder?.close()
            default:
                return false
            }
            return true
        }
    }
}
#endif
