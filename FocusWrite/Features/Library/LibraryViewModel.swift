import Foundation
import Observation

/// Browses and edits the folders and tags of the library.
@MainActor
@Observable
final class LibraryViewModel {
    struct FolderEditorRequest: Identifiable {
        let id = UUID()
        var folder: NoteFolder?
        var parent: NoteFolder?
    }

    private let actions: NoteActions
    private var store: NotesStore { actions.store }

    var tagWithOpenIcons: NoteTag?
    var folderEditor: FolderEditorRequest?
    var folderToRemove: NoteFolder?

    init(actions: NoteActions) {
        self.actions = actions
    }

    var canOrganize: Bool { actions.canOrganize }
    var scope: NoteScope { store.scope }

    func isOpen(_ scope: NoteScope) -> Bool { store.scope == scope }

    func browse(_ scope: NoteScope) { actions.browse(scope) }

    // MARK: - Folders

    /// The folders by the one they’re in. Those at the top are under `nil`.
    var folders: [UUID?: [NoteFolder]] { Dictionary(grouping: store.folders, by: \.parentID) }

    func createFolder(in parent: NoteFolder? = nil) { folderEditor = FolderEditorRequest(parent: parent) }

    func rename(_ folder: NoteFolder) { folderEditor = FolderEditorRequest(folder: folder) }

    func saveFolder(named name: String, for request: FolderEditorRequest) throws {
        if let folder = request.folder {
            try store.renameFolder(folder.id, to: name)
        } else {
            browse(.folder(try store.createFolder(named: name, in: request.parent?.id)))
        }
    }

    func remove(_ folder: NoteFolder) { store.deleteFolder(folder.id) }

    func removalMessage(for folder: NoteFolder) -> String {
        store.folders.contains { $0.parentID == folder.id }
            ? "\(folder.name) and its subfolders will be removed. Their notes will move to Unfiled."
            : "Notes in \(folder.name) will move to Unfiled."
    }

    func setColor(_ color: SidebarIconColor?, for folder: NoteFolder) { store.setIconColor(color, forFolder: folder.id) }

    /// Returns whether any of the notes moved.
    func move(_ notes: [DraggedNote], to folderID: UUID?) -> Bool {
        var moved = false
        for note in notes where store.moveNote(note.id, to: folderID) { moved = true }
        return moved
    }

    // MARK: - Tags

    var tags: [NoteTagBranch] { store.tagTree }
    /// Changes each time a tag is opened, also if it was open already.
    var tagSelectionRequest: UUID { store.tagSelectionRequest }

    func icon(for tag: NoteTag) -> String { store.tagIcon(for: tag) }
    func customIcon(for tag: NoteTag) -> String? { store.customTagIcon(for: tag) }
    func setIcon(_ icon: String?, for tag: NoteTag) { store.setTagIcon(icon, for: tag) }

    func color(for tag: NoteTag) -> SidebarIconColor? { store.iconColor(for: tag) }
    func setColor(_ color: SidebarIconColor?, for tag: NoteTag) { store.setIconColor(color, for: tag) }
}
