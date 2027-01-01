#if os(macOS)
import AppKit

extension Notification.Name {
    /// Sent with the window as its object, around the animation that shows or hides columns.
    static let columnsWillAnimate = Notification.Name("FocusWriteColumnsWillAnimate")
    static let columnsDidAnimate = Notification.Name("FocusWriteColumnsDidAnimate")
}
#endif
