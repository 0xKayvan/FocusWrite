import Observation
import SwiftUI

/// Decides which columns the window shows, and connects the library, the note list and the editor.
///
/// `isCompact` is whether there is only room for one column at a time, as on iPhone.
@MainActor
@Observable
final class WorkspaceViewModel {
    let store: NotesStore
    let preferences: EditorPreferences
    let actions: NoteActions
    let library: LibraryViewModel
    let noteList: NoteListViewModel
    let editor: NoteEditorViewModel

    /// The window where all notes or their titles are searched.
    var librarySearch: NoteLibrarySearchMode?
    @ObservationIgnored private var pendingSearchResult: (note: Note, query: String?)?

    private(set) var width: CGFloat = 0
    private var opensLibraryInNarrowWindow = false
    private var opensContentsInNarrowWindow = false
    private var hasRoomForContents = false
    private var showsCompactContents = false
    /// When the user last opened the table of contents.
    @ObservationIgnored private var contentsOpening: Date?
    #if os(macOS)
    private var splitVisibility = NavigationSplitViewVisibility.all
    let columnProgress = SplitColumnCollapser.Progress()
    #endif

    init(store: NotesStore, preferences: EditorPreferences) {
        self.store = store
        self.preferences = preferences
        actions = NoteActions(store: store, preferences: preferences)
        library = LibraryViewModel(actions: actions)
        noteList = NoteListViewModel(actions: actions)
        editor = NoteEditorViewModel(actions: actions)
    }

    // MARK: - Library and note list

    var hasRoomForLibrary: Bool { width >= 820 }

    /// Whether the window has room for the library, or the user opened it anyway.
    var allowsLibrary: Bool { hasRoomForLibrary || opensLibraryInNarrowWindow }

    var columnVisibility: NavigationSplitViewVisibility {
        #if os(macOS)
        // `SplitColumnCollapser` shows and hides the columns. This only follows it and the system's sidebar button.
        return splitVisibility
        #else
        guard preferences.showsSidebar else { return .detailOnly }
        return preferences.showsLibrarySidebar && allowsLibrary ? .all : .doubleColumn
        #endif
    }

    func setColumnVisibility(_ visibility: NavigationSplitViewVisibility, isCompact: Bool) {
        guard !isCompact else { return }
        #if os(macOS)
        let showsFirst = visibility == .all
        // The system's sidebar button reports its click before anything moves. Accepting that here would update the whole
        // workspace and start a second animation, so only the preference changes and the collapser moves the columns.
        if columnProgress.isFirstOpen == showsFirst { splitVisibility = visibility }
        if columnProgress.showsFirst == showsFirst || columnProgress.isMoving { return }
        #endif
        preferences.showsSidebar = visibility != .detailOnly
        guard visibility != .detailOnly else { return }
        let opensLibrary = visibility != .doubleColumn
        opensLibraryInNarrowWindow = opensLibrary && !hasRoomForLibrary
        if opensLibraryInNarrowWindow { opensContentsInNarrowWindow = false }
        // A narrow window hides the library without changing the preference for wide ones.
        if opensLibrary || hasRoomForLibrary { preferences.showsLibrarySidebar = opensLibrary }
    }

    func widthDidChange(_ width: CGFloat) {
        #if os(macOS)
        // The layout gets wider than the window while the table of contents opens, which must not make room for the library.
        self.width = min(width, columnProgress.windowWidth ?? width)
        #else
        self.width = width
        #endif
    }

    func roomForLibraryDidChange() {
        opensLibraryInNarrowWindow = false
        #if os(macOS)
        // Every step of a resize updates the split view, which would undo the collapser's work if this still had the old value.
        if preferences.showsSidebar, preferences.showsLibrarySidebar { splitVisibility = hasRoomForLibrary ? .all : .doubleColumn }
        #endif
    }

    func browse(_ tag: NoteTag, isCompact: Bool) {
        actions.browse(.tag(tag))
        if !isCompact { preferences.showsSidebar = true }
    }

    // MARK: - Table of contents

    func showsContents(isCompact: Bool) -> Bool {
        guard editor.canEdit else { return false }
        if isCompact { return showsCompactContents }
        return preferences.showsContents && !preferences.hidesContents && (hasRoomForContents || opensContentsInNarrowWindow)
    }

    func setShowsContents(_ shows: Bool, isCompact: Bool) {
        guard editor.canEdit else { return }
        if isCompact {
            showsCompactContents = shows
            return
        }
        contentsOpening = shows ? .now : nil
        opensContentsInNarrowWindow = shows && !hasRoomForContents
        if shows {
            opensLibraryInNarrowWindow = false
            preferences.hidesContents = false
        }
        if shows || hasRoomForContents { preferences.showsContents = shows }
    }

    /// The system closes the table of contents when its divider is dragged to the edge. It can also report it as open while the
    /// window is resized, which must not count as the user opening it.
    func systemDidChangeContents(_ shows: Bool, isCompact: Bool) {
        // Right after opening in a narrow window, it can still be reported as closed.
        let isOpening = contentsOpening.map { Date.now.timeIntervalSince($0) < 0.5 } ?? false
        if !shows, showsContents(isCompact: isCompact), isCompact || !isOpening { setShowsContents(false, isCompact: isCompact) }
    }

    func roomForContentsDidChange(_ hasRoom: Bool) {
        hasRoomForContents = hasRoom
        opensContentsInNarrowWindow = false
    }

    /// The table of contents comes back together with the sidebars.
    func contentsDidReturn() { contentsOpening = .now }

    func closeCompactContents() { showsCompactContents = false }

    // MARK: - Shortcuts and search

    /// Returns whether the shortcut did something.
    func perform(_ shortcut: WritingShortcut, isCompact: Bool) -> Bool {
        switch shortcut {
        case .find: return editor.find()
        case .searchNotes: librarySearch = .allNotes
        case .quickOpen: librarySearch = .titles
        case .contents: setShowsContents(!showsContents(isCompact: isCompact), isCompact: isCompact)
        default: return false
        }
        return true
    }

    /// The note opens when the search has closed, so the editor can take the focus.
    func openAfterSearch(_ note: Note, query: String?) { pendingSearchResult = (note, query) }

    func searchDidClose() {
        guard let (note, query) = pendingSearchResult else { return }
        pendingSearchResult = nil
        if query == nil { editor.closeFinder() }
        store.openSearchResult(note, query: query)
    }

    // MARK: - Changes from outside

    func selectionDidChange() {
        showsCompactContents = false
        editor.noteDidChange()
    }

    func scenePhaseDidChange(_ phase: ScenePhase) {
        guard phase == .active else {
            store.saveNow()
            return
        }
        #if os(iOS)
        store.purgeExpiredTrash()
        #endif
        actions.updateToday()
    }
}
