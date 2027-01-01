import SwiftUI

/// The toolbar buttons of the note list.
struct NoteListButtons: View {
    let model: NoteListViewModel
    @Bindable var preferences: EditorPreferences

    private var actions: NoteActions { model.actions }

    var body: some View {
        options
        primaryButton
    }

    private var options: some View {
        Menu {
            Toggle("Compact List", isOn: $preferences.compactNoteList)
            if model.canSort {
                Picker("Sort By", selection: $preferences.noteListSort) {
                    ForEach(NoteListSort.allCases, id: \.self) { sort in
                        Text(sort.rawValue).tag(sort)
                    }
                }
                .pickerStyle(.inline)
            }
        } label: {
            Lucide.label("Note List Options", "layout-list")
        }
        .menuIndicator(.hidden)
        .help("Note List Options")
    }

    @ViewBuilder private var primaryButton: some View {
        switch model.primaryAction {
        case .emptyTrash:
            Button(action: model.emptyTrash) { Lucide.label("Empty Trash", "trash") }
                .disabled(!model.canEmptyTrash)
                .help("Empty Trash")
        case .openTodaysNote:
            Button(action: actions.openTodaysNote) { Lucide.label(actions.todaysNoteTitle, "calendar-plus") }
                .disabled(!actions.canOrganize)
                .help(actions.todaysNoteTitle)
        case .newNote:
            Button(action: actions.createNote) { Lucide.label("New Note", "notebook-pen") }
                .help("New Note")
        }
    }
}
