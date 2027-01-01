#if os(macOS)
import AppKit
import SwiftUI

/// Shows and hides the first two columns of a split view in one animation. `NavigationSplitView` can only collapse its
/// first column on macOS, and animating the second one separately makes the columns move in steps.
/// Place it in the second column.
struct SplitColumnCollapser: NSViewRepresentable {
    /// What the collapser last asked for. `NavigationSplitView` reports those changes late, when the user may already have
    /// asked for something else, so the workspace uses this to tell them from clicks on the system's sidebar button.
    @MainActor final class Progress {
        fileprivate(set) var showsFirst: Bool?
        /// Whether columns are opening or closing. `NavigationSplitView` can report the state from before that while they move,
        /// which looks like a click on the system's sidebar button.
        fileprivate(set) var isMoving = false
        fileprivate weak var controller: NSSplitViewController?

        var windowWidth: CGFloat? { controller?.splitView.window?.contentLayoutRect.width }

        /// Whether the first column is open right now. Dragging its divider can close it without the collapser.
        var isFirstOpen: Bool? { controller.map { !$0.splitViewItems[0].isCollapsed } }
    }

    struct Columns: Equatable {
        var showsFirst: Bool
        var showsSecond: Bool
    }

    struct Widths: Equatable {
        var first: CGFloat
        var second: CGFloat
    }

    let columns: Columns
    /// The widths from the last time the columns were hidden.
    let savedWidths: Widths
    let animates: Bool
    let progress: Progress
    let saveWidths: (Widths) -> Void

    func makeNSView(context: Context) -> ColumnView {
        let view = ColumnView()
        view.progress = progress
        return view
    }

    func updateNSView(_ view: ColumnView, context: Context) {
        view.animates = animates
        view.onSave = saveWidths
        if view.widths == nil { view.widths = savedWidths }
        view.columns = columns
    }

    final class ColumnView: NSView {
        var animates = false
        var onSave: ((Widths) -> Void)?
        var widths: Widths?
        var columns: Columns? {
            didSet { if columns != oldValue { scheduleUpdate() } }
        }
        var progress: Progress?
        private weak var controller: NSSplitViewController?
        private var hasPlacedColumns = false
        private var isAnimating = false
        private var lastResize: Date?
        private var lastAnimation: Date?

        private static let minimumAnimatedWidth: CGFloat = 1060

        /// Animating the columns while the window changes size makes both fight over the space.
        private var isResizing: Bool { lastResize.map { Date.now.timeIntervalSince($0) < 0.3 } ?? false }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidResize),
                                                   name: NSWindow.didResizeNotification, object: window)
            controller = findController()
            keepWindowWidth()
            progress?.controller = controller
            scheduleUpdate()
        }

        @objc private func windowDidResize() { lastResize = .now }

        // The split view isn't ready for changes while SwiftUI updates its views.
        private func scheduleUpdate() {
            DispatchQueue.main.async { [weak self] in self?.updateColumns() }
        }

        private func updateColumns() {
            // Columns have no reliable widths while they move. `finishAnimation` applies what changed in the meantime.
            guard let controller, let columns, !isAnimating else { return }
            keepWindowWidth()
            progress?.showsFirst = columns.showsFirst
            let first = controller.splitViewItems[0], second = controller.splitViewItems[1]
            // At launch the columns are still settling, so their widths mean nothing and there is nothing to animate.
            guard hasPlacedColumns else {
                hasPlacedColumns = true
                if !columns.showsFirst || !columns.showsSecond { restoreWidths(in: controller) }
                first.isCollapsed = !columns.showsFirst
                second.isCollapsed = !columns.showsSecond
                return
            }
            guard first.isCollapsed == columns.showsFirst || second.isCollapsed == columns.showsSecond else { return }
            progress?.isMoving = true
            // Right after an animation the columns can still be settling.
            if lastAnimation.map({ Date.now.timeIntervalSince($0) > 0.5 }) ?? true { measureWidths(in: controller) }
            if second.isCollapsed, columns.showsSecond { prepareToExpand(in: controller, showsFirst: columns.showsFirst) }

            guard animates, !isResizing, hasRoomToAnimate(in: controller, columns: columns), window?.occlusionState.contains(.visible) == true else {
                let frame = window?.frame
                first.isCollapsed = !columns.showsFirst
                second.isCollapsed = !columns.showsSecond
                // Without an animation, AppKit ignores the collapse behavior and widens the window.
                if let window, let frame, window.frame != frame { window.setFrame(frame, display: true) }
                reportWidths()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.progress?.isMoving = false }
                return
            }
            NotificationCenter.default.post(name: .columnsWillAnimate, object: window)
            isAnimating = true
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.allowsImplicitAnimation = true
                if first.isCollapsed == columns.showsFirst { first.animator().isCollapsed = !columns.showsFirst }
                if second.isCollapsed == columns.showsSecond { second.animator().isCollapsed = !columns.showsSecond }
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated { self?.finishAnimation() }
            }
        }

        private func finishAnimation() {
            lastAnimation = .now
            correctWidths()
            NotificationCenter.default.post(name: .columnsDidAnimate, object: window)
            // Saving updates the workspace, which would have interrupted the animation.
            reportWidths()
            // Let `NavigationSplitView` report this change before the next one starts.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.isAnimating = false
                self?.progress?.isMoving = false
                self?.updateColumns()
            }
        }

        /// When both sidebars open in a narrower window, AppKit keeps the editor as wide as it was, partly outside the window.
        private func hasRoomToAnimate(in controller: NSSplitViewController, columns: Columns) -> Bool {
            guard controller.splitViewItems[1].isCollapsed, columns.showsFirst, columns.showsSecond else { return true }
            return controller.splitView.bounds.width >= Self.minimumAnimatedWidth
        }

        private func reportWidths() {
            if let widths { onSave?(widths) }
        }

        private func measureWidths(in controller: NSSplitViewController) {
            let split = controller.splitView, panes = split.arrangedSubviews
            let showsFirst = !controller.splitViewItems[0].isCollapsed
            if showsFirst { widths?.first = panes[0].frame.width }
            guard !controller.splitViewItems[1].isCollapsed else { return }
            // The second column also extends behind the first one, so measure to its trailing edge.
            widths?.second = panes[1].frame.maxX - (showsFirst ? panes[0].frame.width + split.dividerThickness : 0)
        }

        /// Columns that open again right after they closed can end up with other widths.
        private func correctWidths() {
            guard let controller, let widths, !controller.splitViewItems[0].isCollapsed, !controller.splitViewItems[1].isCollapsed else { return }
            let split = controller.splitView, panes = split.arrangedSubviews
            guard abs(panes[0].frame.width - widths.first) > 2 || abs(panes[1].frame.maxX - widths.first - widths.second) > 2 else { return }
            restoreWidths(in: controller)
        }

        /// AppKit doesn't keep the widths of columns that were hidden when the app quit.
        private func restoreWidths(in controller: NSSplitViewController) {
            guard let widths else { return }
            let split = controller.splitView
            controller.splitViewItems[0].isCollapsed = false
            controller.splitViewItems[1].isCollapsed = false
            split.layoutSubtreeIfNeeded()
            split.setPosition(widths.first, ofDividerAt: 0)
            split.setPosition(widths.first + split.dividerThickness + widths.second, ofDividerAt: 1)
            split.layoutSubtreeIfNeeded()
        }

        /// A column expands to the width its view had. AppKit leaves out the part behind the first column, which would
        /// make the second one too narrow.
        private func prepareToExpand(in controller: NSSplitViewController, showsFirst: Bool) {
            guard let widths else { return }
            let split = controller.splitView, panes = split.arrangedSubviews
            let leading = showsFirst ? widths.first + split.dividerThickness : 0
            let available = split.bounds.width - controller.splitViewItems[2].minimumThickness - split.dividerThickness
            panes[1].setFrameSize(NSSize(width: min(leading + widths.second, available), height: panes[1].frame.height))
        }

        /// By default AppKit can widen the window to make room for a sidebar or the table of contents.
        private func keepWindowWidth() {
            var ancestor = superview
            while let view = ancestor {
                if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController {
                    for item in controller.splitViewItems {
                        item.collapseBehavior = .preferResizingSiblingsWithFixedSplitView
                    }
                }
                ancestor = view.superview
            }
        }

        private func findController() -> NSSplitViewController? {
            var ancestor = superview
            while let view = ancestor {
                if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController,
                   controller.splitViewItems.count == 3 {
                    return controller
                }
                ancestor = view.superview
            }
            return nil
        }
    }
}
#endif
