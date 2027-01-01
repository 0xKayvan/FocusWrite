import SwiftUI

struct FocusSettingsView: View {
    @Bindable var preferences: EditorPreferences

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Paragraph Focus", isOn: $preferences.dimsParagraphs)
            Divider().overlay(palette.rule)
            Toggle("Typewriter Mode", isOn: $preferences.typewriterMode)
            Divider().overlay(palette.rule)
            #if os(macOS)
            Toggle("Show Sidebars", isOn: $preferences.showsSidebar)
            Toggle("Show Library Beside Notes", isOn: $preferences.showsLibrarySidebar)
            #else
            Toggle("Show Sidebars on Wide Screens", isOn: $preferences.showsSidebar)
            Toggle("Show Library Beside Notes", isOn: $preferences.showsLibrarySidebar)
            #endif
        }
    }
}
