import SwiftUI

extension View {
    /// Closes the sheet this is in when its window is clicked outside the sheet. iOS has its own gestures for that.
    func closesOnOutsideClick() -> some View {
        #if os(macOS)
        modifier(OutsideClickCloser())
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct OutsideClickCloser: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.background(OutsideClickView { dismiss() })
    }
}

private struct OutsideClickView: NSViewRepresentable {
    let onClick: () -> Void

    func makeNSView(context: Context) -> ClickView { ClickView() }

    func updateNSView(_ view: ClickView, context: Context) {
        view.onClick = onClick
    }

    static func dismantleNSView(_ view: ClickView, coordinator: ()) { view.removeMonitor() }

    final class ClickView: NSView {
        var onClick: (() -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                let handled = MainActor.assumeIsolated {
                    guard let self, let parent = self.window?.sheetParent, event.window === parent,
                          let onClick = self.onClick else { return false }
                    onClick()
                    return true
                }
                // The click only closes the sheet. It must not also press what is under it.
                return handled ? nil : event
            }
        }

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
#endif
