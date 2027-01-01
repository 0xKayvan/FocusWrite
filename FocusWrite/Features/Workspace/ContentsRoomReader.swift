import SwiftUI

/// Reports whether the window has room for the table of contents beside the open sidebars.
///
/// This and the other small views here read the sidebar preferences themselves. If the workspace read them, hiding the sidebars
/// would update every column and the toolbar before the animation could start.
struct ContentsRoomReader: View {
    let preferences: EditorPreferences
    let width: CGFloat
    let onChange: (Bool) -> Void

    private var hasRoom: Bool {
        // While the contents are hidden with the sidebars, this stays the same, so they come back together.
        guard preferences.showsSidebar || preferences.hidesContents else { return width >= 580 }
        // Counts a library that is only hidden because the window is narrow. Otherwise the table of contents would take its
        // place the moment it closes.
        let library = preferences.showsLibrarySidebar ? preferences.librarySidebarWidth : 0
        return width >= 580 + preferences.noteListSidebarWidth + library
    }

    var body: some View {
        Color.clear.onChange(of: hasRoom, initial: true) { _, hasRoom in onChange(hasRoom) }
    }
}
