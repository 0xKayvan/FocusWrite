#if os(macOS)
import AppKit
import SwiftUI

struct DesktopWindowAttachment: NSViewRepresentable {
    let desktop: DesktopController

    func makeNSView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        view.onAttach = { desktop.connectEditor($0) }
        return view
    }

    func updateNSView(_ view: AttachmentView, context: Context) {}

    final class AttachmentView: NSView {
        var onAttach: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onAttach?(window) }
        }
    }
}
#endif
