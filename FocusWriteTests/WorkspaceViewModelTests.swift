import Foundation
import SwiftUI
import Testing

@MainActor
struct WorkspaceViewModelTests {
    private let library = TestLibrary()
    private let preferences = EditorPreferences(defaults: TestDefaults())
    private let model: WorkspaceViewModel

    init() {
        model = WorkspaceViewModel(store: library.store, preferences: preferences)
    }

    private func addNote(_ text: String = "# Note") -> Note {
        let id = library.add(text)
        library.store.select(id)
        return library.store.notes.first { $0.id == id }!
    }

    @Test func deletingAsksFirst() {
        let note = addNote()
        model.actions.removal = .moveToTrash(note)
        #expect(library.store.status(for: note.id) == .active)
        model.actions.confirm(.moveToTrash(note))
        #expect(library.store.status(for: note.id).deletedAt != nil)
        model.actions.browse(.trash)
        #expect(model.noteList.primaryAction == .emptyTrash && model.noteList.canEmptyTrash)
        model.noteList.emptyTrash()
        #expect(model.actions.removal?.title == "Empty Trash")
        model.actions.confirm(.emptyTrash([note.id]))
        #expect(model.noteList.notes.isEmpty && model.noteList.emptyMessage == "Trash is empty")
    }

    @Test func rowsDescribeNotes() throws {
        let note = addNote()
        try library.store.setTags(["a", "b", "c"].map { NoteTag($0)! }, for: note.id)
        let row = model.noteList.row(for: note)
        #expect(row.title == "Note" && row.isSelected && row.canDrag)
        #expect(row.tags.count == 2 && row.hiddenTagCount == 1)
        #expect(row.date == .edited(note.modified))
        model.actions.archive(note)
        #expect(!model.noteList.row(for: note).canDrag && model.noteList.row(for: note).tags.isEmpty)
    }

    @Test func libraryEditsFolders() throws {
        model.library.createFolder()
        let request = try #require(model.library.folderEditor)
        try model.library.saveFolder(named: "Work", for: request)
        let folder = try #require(library.store.folders.first)
        #expect(model.library.isOpen(.folder(folder.id)))
        #expect(model.actions.compactColumn == .content)
        let note = addNote()
        #expect(model.library.move([DraggedNote(id: note.id)], to: folder.id))
        #expect(library.store.folderID(for: note.id) == folder.id)
        model.library.remove(folder)
        #expect(library.store.folders.isEmpty && library.store.folderID(for: note.id) == nil)
    }

    @Test func editorFollowsTheSelection() {
        let note = addNote("# Boats\n\nblue boats")
        #expect(model.editor.title == "Boats" && model.editor.canEdit)
        #expect(model.editor.outline(for: note) === model.editor.outline(for: note))
        #expect(model.perform(.find, isCompact: false) && model.editor.finder.isPresented)
        model.editor.closeFinder()
        model.openAfterSearch(note, query: "blue")
        model.searchDidClose()
        model.editor.showRequestedMatches()
        #expect(model.editor.finder.isPresented)
        model.actions.confirm(.moveToTrash(note))
        model.actions.browse(.trash)
        #expect(!model.editor.canEdit && !model.perform(.find, isCompact: false))
    }

    @Test func contentsOpenInNarrowWindowsWithoutChangingWideOnes() {
        _ = addNote()
        preferences.showsContents = false
        model.widthDidChange(700)
        model.roomForContentsDidChange(false)
        model.setShowsContents(true, isCompact: false)
        #expect(model.showsContents(isCompact: false) && preferences.showsContents)
        // Reported as closed right after opening.
        model.systemDidChangeContents(false, isCompact: false)
        #expect(model.showsContents(isCompact: false))
        model.setShowsContents(false, isCompact: false)
        #expect(!model.showsContents(isCompact: false) && preferences.showsContents)
        model.roomForContentsDidChange(true)
        #expect(model.showsContents(isCompact: false))
        #expect(!model.showsContents(isCompact: true))
        #expect(model.perform(.contents, isCompact: true) && model.showsContents(isCompact: true))
        model.selectionDidChange()
        #expect(!model.showsContents(isCompact: true))
    }

    @Test func libraryNeedsRoom() {
        model.widthDidChange(819)
        #expect(!model.hasRoomForLibrary && !model.allowsLibrary)
        model.widthDidChange(820)
        #expect(model.allowsLibrary)
    }

    @Test func searchShortcutsOpenSearch() {
        #expect(model.perform(.searchNotes, isCompact: false) && model.librarySearch == .allNotes)
        #expect(model.perform(.quickOpen, isCompact: false) && model.librarySearch == .titles)
    }
}
