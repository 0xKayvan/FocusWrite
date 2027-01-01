import Foundation
import Observation

/// How much the toolbar can show while the search field is open. Only the toolbar reads this, so resizing the editor doesn't
/// update the rest of the window.
@MainActor
@Observable
final class NoteToolbarRoom {
    struct Fit: Equatable {
        var showsOptions = true
        var findField = NoteFindBar.Size.full

        init() {}

        /// The space left for the search field and the writing options.
        init(available: CGFloat) {
            showsOptions = available >= 430
            findField = available >= 300 ? .full : available >= 240 ? .medium : .small
        }
    }

    var fit = Fit()
}
