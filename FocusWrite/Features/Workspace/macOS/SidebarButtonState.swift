#if os(macOS)
import SwiftUI

struct SidebarButtonState: View {
    let preferences: EditorPreferences
    let hasContrastingSidebars: Bool
    let allowsLibrary: Bool

    var body: some View {
        // With the library closed, the button sits on light glass and is readable as it is.
        let showsLibrary = preferences.showsSidebar && preferences.showsLibrarySidebar && allowsLibrary
        // With both sidebars hidden, the button beside the editor brings them back.
        SystemSidebarButton(isInverted: hasContrastingSidebars && showsLibrary, isHidden: !preferences.showsSidebar)
    }
}
#endif
