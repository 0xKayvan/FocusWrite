import SwiftUI

/// The search and writing options of a note. On macOS, searching the note expands the search button into a field.
struct NoteToolbar<Search: View>: ToolbarContent {
    let preferences: EditorPreferences
    let finder: NoteFindSession
    let room: NoteToolbarRoom
    var showsNoteTools = true
    @ViewBuilder let search: Search

    private var showsFindField: Bool {
        #if os(macOS)
        showsNoteTools && finder.isPresented
        #else
        false
        #endif
    }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            search
            if showsFindField {
                NoteFindBar(finder: finder, palette: preferences.theme.palette, size: room.fit.findField)
                    .frame(width: room.fit.findField.width)
            }
        }
        if showsNoteTools, !showsFindField || room.fit.showsOptions {
            // Gives the items on each side their own glass.
            if #available(macOS 26, iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                ParagraphFocusToggle(preferences: preferences)
                TypewriterToggle(preferences: preferences)
                Menu { WritingWidthPicker(preferences: preferences) } label: {
                    Lucide.label("Writing Width", "ruler-dimension-line")
                }
                .menuIndicator(.hidden)
                .help("Writing Width")
                .accessibilityValue(preferences.width.rawValue)
            }
        }
    }
}
