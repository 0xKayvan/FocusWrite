#if os(macOS)
import SwiftUI

struct SidebarColumns: View {
    let preferences: EditorPreferences
    let allowsLibrary: Bool
    let animates: Bool
    let progress: SplitColumnCollapser.Progress

    var body: some View {
        SplitColumnCollapser(
            columns: .init(showsFirst: preferences.showsSidebar && preferences.showsLibrarySidebar && allowsLibrary,
                           showsSecond: preferences.showsSidebar),
            savedWidths: .init(first: max(170, preferences.librarySidebarWidth), second: max(200, preferences.noteListSidebarWidth)),
            animates: animates,
            progress: progress
        ) { widths in
            if abs(preferences.librarySidebarWidth - widths.first) > 1 { preferences.librarySidebarWidth = widths.first }
            if abs(preferences.noteListSidebarWidth - widths.second) > 1 { preferences.noteListSidebarWidth = widths.second }
        }
    }
}
#endif
