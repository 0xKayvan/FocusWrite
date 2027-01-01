import SwiftUI

struct SidebarsToggle: View {
    let preferences: EditorPreferences

    var body: some View {
        let title = preferences.showsSidebar ? "Hide Sidebars" : "Show Sidebars"
        Toggle(isOn: Binding {
            !preferences.showsSidebar
        } set: { hides in
            preferences.showsSidebar = !hides
        }) {
            Lucide.label(title, preferences.showsSidebar ? "expand" : "shrink")
        }
        .help(title)
    }
}
