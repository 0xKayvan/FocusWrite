#if os(macOS)
import AppKit
import SwiftUI

/// Recolors the system's sidebar button. The system draws it for a light window in Lamplight, so it would be dark on dark
/// above the dark sidebar. SwiftUI adds the button to the toolbar itself and offers no way to style it.
struct SidebarButtonColor: NSViewRepresentable {
    let isInverted: Bool

    func makeNSView(context: Context) -> ToolbarView { ToolbarView() }

    func updateNSView(_ view: ToolbarView, context: Context) { view.isInverted = isInverted }

    final class ToolbarView: NSView {
        var isInverted = false {
            didSet { if isInverted != oldValue { scheduleUpdate() } }
        }

        override init(frame: NSRect) {
            super.init(frame: frame)
            // SwiftUI replaces items when a column opens or closes.
            NotificationCenter.default.addObserver(self, selector: #selector(toolbarWillAddItem),
                                                   name: NSToolbar.willAddItemNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scheduleUpdate()
        }

        @objc private func toolbarWillAddItem(_ notification: Notification) {
            if notification.object as? NSToolbar === window?.toolbar { scheduleUpdate() }
        }

        private func scheduleUpdate() {
            DispatchQueue.main.async { [weak self] in self?.updateButton() }
        }

        private func updateButton() {
            for item in window?.toolbar?.items ?? [] where item.itemIdentifier.rawValue.contains("toggleSidebar") {
                guard let view = item.view, view.contentFilters.isEmpty == isInverted else { continue }
                view.wantsLayer = true
                view.layerUsesCoreImageFilters = isInverted
                view.contentFilters = isInverted ? [CIFilter(name: "CIColorInvert")].compactMap { $0 } : []
            }
        }
    }
}
#endif
