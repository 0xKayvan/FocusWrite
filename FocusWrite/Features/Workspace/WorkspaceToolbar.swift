import SwiftUI

/// The toolbar above the note.
struct WorkspaceToolbar: ToolbarContent {
    let model: WorkspaceViewModel
    let isCompact: Bool

    private var preferences: EditorPreferences { model.preferences }
    private var showsNoteTools: Bool { !model.editor.isInTrash }

    var body: some ToolbarContent {
        if isCompact {
            ToolbarItemGroup(placement: .primaryAction) {
                SearchMenu(model: model, isCompact: isCompact)
                if showsNoteTools {
                    ContentsToggle(model: model, isCompact: isCompact)
                    Menu {
                        ParagraphFocusToggle(preferences: preferences)
                        TypewriterToggle(preferences: preferences)
                        WritingWidthPicker(preferences: preferences)
                    } label: {
                        Lucide.label("More", "ellipsis")
                    }
                }
            }
        } else {
            #if os(macOS)
            // The navigation placement would put it above the note list. Here the space after it keeps it at the leading edge.
            ToolbarItem(placement: .primaryAction) { SidebarsToggle(preferences: preferences) }
            #else
            ToolbarItem(placement: .topBarLeading) { SidebarsToggle(preferences: preferences) }
            #endif
            if #available(macOS 26, iOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            NoteToolbar(preferences: preferences, finder: model.editor.finder, room: model.editor.toolbarRoom, showsNoteTools: showsNoteTools) {
                SearchMenu(model: model, isCompact: isCompact)
            }
            #if os(iOS)
            if showsNoteTools {
                if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .primaryAction) }
                ToolbarItem(placement: .primaryAction) { ContentsToggle(model: model, isCompact: isCompact) }
            }
            #endif
        }
    }
}

struct ContentsToggle: View {
    let model: WorkspaceViewModel
    let isCompact: Bool

    var body: some View {
        Toggle(isOn: Binding {
            model.showsContents(isCompact: isCompact)
        } set: { shows in
            model.setShowsContents(shows, isCompact: isCompact)
        }) {
            Lucide.label("Table of Contents", "table-of-contents")
        }
        .disabled(model.editor.note == nil)
        .keyboardShortcut(WritingShortcut.contents.keyboardShortcut)
        .help("Table of Contents")
    }
}

private struct SearchMenu: View {
    let model: WorkspaceViewModel
    let isCompact: Bool

    var body: some View {
        Menu {
            button("Find in Note", .find)
                .disabled(!model.editor.canEdit)
            button("Search All Notes", .searchNotes)
            button("Open Note by Title", .quickOpen)
        } label: {
            Lucide.label("Search Notes", "search-sparkles")
        }
        .menuIndicator(.hidden)
        .help("Search Notes")
    }

    private func button(_ title: String, _ shortcut: WritingShortcut) -> some View {
        Button(title) { _ = model.perform(shortcut, isCompact: isCompact) }
            .keyboardShortcut(shortcut.keyboardShortcut)
    }
}
