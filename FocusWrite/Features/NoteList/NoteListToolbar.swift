import SwiftUI

struct NoteListToolbar<Items: View>: ToolbarContent {
    let preferences: EditorPreferences
    let isCompact: Bool
    @ViewBuilder let items: Items

    private var isHidden: Bool {
        #if os(macOS)
        !preferences.showsSidebar
        #else
        false
        #endif
    }

    var body: some ToolbarContent {
        if !isHidden {
            if #available(macOS 26, iOS 26, *), !isCompact {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) { items }
        }
    }
}
