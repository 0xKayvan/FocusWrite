import SwiftUI

struct WorkspaceView: View {
    let store: NotesStore
    @Bindable var preferences: EditorPreferences
    #if os(macOS)
    @Binding var showsFontPicker: Bool
    var openMiniEditor: ((UUID) -> Void)?
    #endif

    @State private var noteRemoval: NoteRemoval?
    @State private var noteActionError: String?
    @State private var compactColumn = NavigationSplitViewColumn.detail
    @State private var showsCompactContents = false
    @State private var workspaceWidth: CGFloat = 0
    @State private var opensLibraryInNarrowWindow = false
    @State private var opensContentsInNarrowWindow = false
    @State private var hasRoomForContents = false
    @State private var contentsOpening = ContentsOpening()
    @State private var outlines = NoteOutlines()
    @State private var finder = NoteFindSession()
    @State private var toolbarRoom = NoteToolbarRoom()
    @State private var librarySearch: NoteLibrarySearchMode?
    @State private var pendingSearchResult: (Note, String?)?
    @State private var tagsCandidate: Note?
    @State private var today = DailyNoteDay()
    @State private var dateCandidate: Note?
    #if os(iOS)
    @State private var showsSettings = false
    #else
    @State private var splitVisibility = NavigationSplitViewVisibility.all
    @State private var columnProgress = SplitColumnCollapser.Progress()
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var compactNavigation: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }

    private var palette: EditorPalette { preferences.theme.palette }
    private var browserPalette: EditorPalette { preferences.theme.browserPalette }

    private enum NoteRemoval {
        case moveToTrash(Note)
        case permanentlyDelete(Note)
        case emptyTrash([UUID])

        var title: String {
            switch self {
            case .moveToTrash: "Move to Trash"
            case .permanentlyDelete: "Delete Permanently"
            case .emptyTrash: "Empty Trash"
            }
        }

        var message: Text {
            switch self {
            case .moveToTrash(let note):
                Text("“\(note.title)” will be permanently deleted after 30 days in Trash.")
            case .permanentlyDelete(let note):
                Text("“\(note.title)” will be permanently deleted.")
            case .emptyTrash:
                Text("Every note currently in Trash will be permanently deleted.")
            }
        }
    }

    private let noteRowSpacing: CGFloat = 3
    private let dividerWidth: CGFloat = 1

    private var minimumRowHeight: CGFloat {
        #if os(macOS)
        28
        #else
        44
        #endif
    }

    var body: some View {
        noteActionAlerts(for: workspace)
    }

    // MARK: - Columns

    private var hasRoomForLibrary: Bool { workspaceWidth >= 820 }

    /// Whether the window has room for the library, or the user opened it anyway.
    private var allowsLibrary: Bool { hasRoomForLibrary || opensLibraryInNarrowWindow }

    private var columnVisibility: Binding<NavigationSplitViewVisibility> {
        Binding {
            #if os(macOS)
            // `SplitColumnCollapser` shows and hides the columns. This only follows it and the system's sidebar button.
            return splitVisibility
            #else
            guard preferences.showsSidebar else { return .detailOnly }
            return preferences.showsLibrarySidebar && allowsLibrary ? .all : .doubleColumn
            #endif
        } set: { visibility in
            guard !compactNavigation else { return }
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
    }

    private var hasEditableNote: Bool { store.scope != .trash && store.selectedNote != nil }

    private var showsContents: Binding<Bool> {
        Binding {
            guard hasEditableNote else { return false }
            if compactNavigation { return showsCompactContents }
            return preferences.showsContents && !preferences.hidesContents && (hasRoomForContents || opensContentsInNarrowWindow)
        } set: { shows in
            guard hasEditableNote else { return }
            if compactNavigation {
                showsCompactContents = shows
                return
            }
            contentsOpening.date = shows ? .now : nil
            opensContentsInNarrowWindow = shows && !hasRoomForContents
            if shows {
                opensLibraryInNarrowWindow = false
                preferences.hidesContents = false
            }
            if shows || hasRoomForContents { preferences.showsContents = shows }
        }
    }

    /// The system closes the table of contents when its divider is dragged to the edge. It can also report it as open while the
    /// window is resized, which must not count as the user opening it.
    private var inspectorVisibility: Binding<Bool> {
        Binding {
            showsContents.wrappedValue
        } set: { shows in
            // Right after opening in a narrow window, it can still be reported as closed.
            let isOpening = contentsOpening.date.map { Date.now.timeIntervalSince($0) < 0.5 } ?? false
            if !shows, showsContents.wrappedValue, compactNavigation || !isOpening { showsContents.wrappedValue = false }
        }
    }

    private var workspace: some View {
        NavigationSplitView(columnVisibility: columnVisibility, preferredCompactColumn: $compactColumn) {
            libraryPane
                .navigationSplitViewColumnWidth(min: 170, ideal: max(170, preferences.initialLibraryWidth), max: 340)
        } content: {
            noteListPane
                .modifier(NoteListWidth(preferences: preferences, allowsLibrary: allowsLibrary))
        } detail: {
            editorPane
                // Small enough for the note list and the table of contents to fit beside it in the smallest window.
                .navigationSplitViewColumnWidth(min: 220, ideal: 640)
        }
        .navigationSplitViewStyle(.balanced)
        // Outside the split view, the table of contents gets its own part of the toolbar, so the note's buttons stay above the note.
        .inspector(isPresented: inspectorVisibility) {
            contentsPane
                .foregroundStyle(palette.ink)
                .tint(palette.accent)
                .inspectorColumnWidth(min: 180, ideal: 216, max: max(216, min(320, workspaceWidth - 600)))
                #if os(macOS)
                .toolbar {
                    if store.scope != .trash {
                        if #available(macOS 26, *) {
                            ToolbarSpacer(.flexible, placement: .primaryAction)
                        }
                        ToolbarItem(placement: .primaryAction) { contentsToggle }
                    }
                }
                #endif
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            #if os(macOS)
            // The layout gets wider than the window while the table of contents opens, which must not make room for the library.
            workspaceWidth = min(width, columnProgress.windowWidth ?? width)
            #else
            workspaceWidth = width
            #endif
        }
        .onChange(of: hasRoomForLibrary) { _, hasRoom in
            opensLibraryInNarrowWindow = false
            #if os(macOS)
            // Every step of a resize updates the split view, which would undo the collapser's work if this still had the old value.
            if preferences.showsSidebar, preferences.showsLibrarySidebar { splitVisibility = hasRoom ? .all : .doubleColumn }
            #endif
        }
        .onChange(of: preferences.hidesContents) { _, hides in
            if !hides { contentsOpening.date = .now }
        }
        .background {
            ContentsRoomReader(preferences: preferences, width: workspaceWidth) { hasRoom in
                hasRoomForContents = hasRoom
                opensContentsInNarrowWindow = false
            }
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        #if os(macOS)
        // The sidebar's glass takes its color from the window behind it.
        .containerBackground(browserPalette.paper, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            store.saveNow()
        }
        .sheet(isPresented: $showsFontPicker) {
            FontPicker(preferences: preferences)
        }
        #else
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: preferences)
        }
        #endif
        .sheet(item: $tagsCandidate) { note in
            NoteTagEditor(store: store, note: note, palette: palette)
                .closesOnOutsideClick()
        }
        .sheet(item: $dateCandidate) { note in
            DailyNoteDateEditor(store: store, note: note, palette: palette)
        }
        .sheet(item: $librarySearch, onDismiss: openPendingSearchResult) { mode in
            NoteLibrarySearchView(notes: store.activeNotes, mode: mode, palette: palette) { note, query in
                pendingSearchResult = (note, query)
            }
            .closesOnOutsideClick()
        }
        .preferredColorScheme(preferences.theme.colorScheme)
        #if os(macOS)
        .background {
            SidebarButtonState(preferences: preferences, hasContrastingSidebars: hasContrastingSidebars, allowsLibrary: allowsLibrary)
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            #if os(iOS)
            if phase == .active { store.purgeExpiredTrash() }
            #endif
            if phase == .active { today = DailyNoteDay() }
            if phase != .active { store.saveNow() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            today = DailyNoteDay()
        }
        .onChange(of: store.selectedID) { _, _ in
            showsCompactContents = false
            if store.findRequest?.noteID != store.selectedID { finder.close(restoreFocus: false) }
        }
        .onChange(of: store.findRequest, initial: true) { _, request in
            guard let request, let note = store.selectedNote, note.id == request.noteID else { return }
            finder.open(query: request.query)
            finder.update(source: note.text, reset: true)
        }
        .onDisappear { store.saveNow() }
    }

    // MARK: - Library and notes

    private var libraryPane: some View {
        NoteBrowserSections(store: store, palette: browserPalette, browse: browse, selectNewFolder: { id in
            browse(.folder(id))
        }) {
            settingsButton
        }
        .navigationTitle("Library")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .columnHeader { ColumnTitle(title: "Library").padding(.bottom, 8) }
        #endif
        .background {
            // Glass over a light window can't be dark enough for Lamplight's sidebar.
            if hasContrastingSidebars { browserPalette.sidebar.ignoresSafeArea() }
        }
        .modifier(BrowserColors(theme: preferences.theme))
    }

    /// Lamplight pairs a light editor with dark sidebars.
    private var hasContrastingSidebars: Bool { preferences.theme.browserColorScheme != preferences.theme.colorScheme }

    private var noteListPane: some View {
        noteList
            .navigationTitle(store.scopeTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(macOS)
            .columnHeader {
                NoteListTitle(store: store, preferences: preferences, allowsLibrary: allowsLibrary, animates: !reduceMotion)
            }
            .background {
                if workspaceWidth > 0 {
                    SidebarColumns(preferences: preferences, allowsLibrary: allowsLibrary, animates: !reduceMotion,
                                   progress: columnProgress)
                }
            }
            .toolbar(removing: .title)
            #endif
            .background(browserPalette.paper.ignoresSafeArea())
            .modifier(BrowserColors(theme: preferences.theme))
            .toolbar {
                NoteListToolbar(preferences: preferences, isCompact: compactNavigation) {
                    noteListOptions
                    noteListAction
                }
            }
    }

    private var noteList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: noteRowSpacing) {
                    let notes = store.visibleNotes(sortedBy: preferences.noteListSort)
                    if notes.isEmpty {
                        Text(emptyScopeMessage)
                            .font(.subheadline)
                            .foregroundStyle(browserPalette.secondary)
                            .padding(8)
                    }
                    ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                        let month = dailyNoteMonth(note)
                        let hasNextNote = index + 1 < notes.count && dailyNoteMonth(notes[index + 1]) == month
                        if let month, index == 0 || dailyNoteMonth(notes[index - 1]) != month {
                            Text(month)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(browserPalette.secondary)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 10)
                                .frame(minHeight: 24)
                                .accessibilityAddTraits(.isHeader)
                        }
                        noteRow(note)
                            .padding(.bottom, hasNextNote ? noteRowSpacing + dividerWidth : 0)
                            .background(alignment: .bottom) {
                                if hasNextNote, note.id != store.selectedID, notes[index + 1].id != store.selectedID {
                                    Rectangle().fill(browserPalette.rule)
                                        .frame(height: dividerWidth)
                                        .padding(.horizontal, 8)
                                }
                            }
                            .id(note.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .onChange(of: store.selectedID, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: store.scope) { _, _ in
                if let id = store.selectedID { proxy.scrollTo(id) }
            }
        }
    }

    private func dailyNoteMonth(_ note: Note) -> String? {
        store.scope == .daily ? store.dailyNoteDay(for: note.id)?.monthTitle : nil
    }

    private var emptyScopeMessage: String {
        switch store.scope {
        case .daily: "No daily notes"
        case .archive: "No archived notes"
        case .trash: "Trash is empty"
        default: "No notes"
        }
    }

    private func noteActionAlerts(for content: some View) -> some View {
        content
            .alert((noteRemoval?.title ?? "Delete Note") + "?", isPresented: Binding(
                get: { noteRemoval != nil },
                set: { if !$0 { noteRemoval = nil } }
            ), presenting: noteRemoval) { removal in
                Button(removal.title, role: .destructive) { confirmRemoval(removal) }
                Button("Cancel", role: .cancel) {}
            } message: { removal in
                removal.message
            }
            .alert("Couldn’t Update Note", isPresented: Binding(
                get: { noteActionError != nil },
                set: { if !$0 { noteActionError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(noteActionError ?? "")
            }
    }

    private func performNoteAction(_ action: () throws -> Void) {
        do { try action() }
        catch { noteActionError = error.localizedDescription }
    }

    private func confirmRemoval(_ removal: NoteRemoval) {
        let sort = preferences.noteListSort
        performNoteAction {
            switch removal {
            case .moveToTrash(let note): try store.deleteNote(note.id, sort: sort)
            case .permanentlyDelete(let note): try store.permanentlyDeleteNotes([note.id], sort: sort)
            case .emptyTrash(let ids): try store.permanentlyDeleteNotes(ids, sort: sort)
            }
        }
    }

    private var noteListOptions: some View {
        Menu {
            Toggle("Compact List", isOn: $preferences.compactNoteList)
            if store.scope != .daily {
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

    private var dailyNoteTitle: String {
        store.dailyNoteID(for: today) == nil ? "New Daily Note" : "Open Today’s Note"
    }

    @ViewBuilder private var noteListAction: some View {
        if store.scope == .trash {
            Button { noteRemoval = .emptyTrash(store.visibleNotes.map(\.id)) } label: { Lucide.label("Empty Trash", "trash") }
                .disabled(store.visibleNotes.isEmpty)
                .help("Empty Trash")
        } else if store.scope == .daily {
            Button {
                store.openDailyNote()
                compactColumn = .detail
            } label: {
                Lucide.label(dailyNoteTitle, "calendar-plus")
            }
            .disabled(store.organizationLoadError != nil)
            .help(dailyNoteTitle)
        } else {
            Button {
                store.createNote()
                compactColumn = .detail
            } label: {
                Lucide.label("New Note", "notebook-pen")
            }
            .help("New Note")
        }
    }

    @ViewBuilder private func noteRow(_ note: Note) -> some View {
        let isSelected = note.id == store.selectedID
        let status = store.status(for: note.id)
        let tags = status == .active ? store.tags(for: note.id) : []
        let folderPath: String? = if case .folder = store.scope {
            nil
        } else {
            store.folderPath(forNote: note.id)
        }
        let row = Button {
            #if os(macOS)
            if status.deletedAt == nil, let openMiniEditor, let event = NSApp.currentEvent,
               event.type == .leftMouseUp, event.clickCount == 2 {
                openMiniEditor(note.id)
                return
            }
            #endif
            store.select(note.id)
            compactColumn = .detail
        } label: {
            noteRowLabel(note, tags: tags, folderPath: folderPath, isSelected: isSelected)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, preferences.compactNoteList ? 5 : 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: browserPalette, isActive: isSelected,
                                       highlightVerticalOutset: noteRowSpacing + dividerWidth))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            noteActions(note)
                .labelStyle(.titleAndIcon)
        }
        if status == .active, store.organizationLoadError == nil {
            row.draggable(DraggedNote(id: note.id))
        } else {
            row
        }
    }

    private func noteTitle(_ note: Note, isSelected: Bool) -> some View {
        Text(note.title)
            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
            .lineLimit(1)
    }

    private func noteRowLabel(_ note: Note, tags: [NoteTag], folderPath: String?, isSelected: Bool) -> some View {
        let isCompact = preferences.compactNoteList
        let dailyDate = store.scope == .daily ? nil : store.dailyNoteDay(for: note.id)?.date
        return HStack(alignment: .top, spacing: 9) {
            if !isCompact {
                Lucide.image(store.scope == .daily ? "calendar-days" : "file-text")
                    .foregroundStyle(isSelected ? browserPalette.accent : browserPalette.secondary)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    noteTitle(note, isSelected: isSelected)
                    if isCompact, store.scope == .daily,
                       let dayLabel = compactDayLabel(note) {
                        Spacer(minLength: 0)
                        Text(dayLabel)
                            .font(.system(size: 11))
                            .foregroundStyle(browserPalette.secondary)
                            .fixedSize()
                    }
                    if isCompact, let dailyDate {
                        let label = "Daily Note, \(dailyDate.formatted(.dateTime.month(.abbreviated).day().year()))"
                        Spacer(minLength: 0)
                        Lucide.image("calendar-days", size: 12)
                            .foregroundStyle(browserPalette.secondary)
                            .help(label)
                            .accessibilityLabel(label)
                    }
                }
                if !isCompact {
                    noteDate(note)
                        .font(.system(size: 11))
                        .foregroundStyle(browserPalette.secondary)
                }
                if !isCompact, let dailyDate {
                    Label {
                        Text("Daily Note · \(dailyDate, format: .dateTime.month(.abbreviated).day().year())").lineLimit(1)
                    } icon: {
                        Lucide.image("calendar-days", size: 12)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(browserPalette.secondary)
                }
                if let folderPath {
                    Label {
                        Text(folderPath).lineLimit(1).truncationMode(.head)
                    } icon: {
                        Lucide.image("folder", size: 12)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(browserPalette.secondary)
                    .help(folderPath)
                    .accessibilityLabel("Folder \(folderPath)")
                }
                if !isCompact, !tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(tags.prefix(2)) { tag in
                            NoteTagPill(tag: tag, palette: browserPalette, icon: store.tagIcon(for: tag), showsFullPath: false)
                        }
                        if tags.count > 2 {
                            Text("+\(tags.count - 2)")
                                .font(.caption2)
                                .foregroundStyle(browserPalette.secondary)
                                .fixedSize()
                                .accessibilityLabel("\(tags.count - 2) more tags")
                        }
                    }
                }
            }
        }
    }

    private func compactDayLabel(_ note: Note) -> String? {
        guard let day = store.dailyNoteDay(for: note.id) else { return nil }
        if let relative = day.relativeTitle(to: today) { return relative }
        return day.isAutomaticTitle(note.title) ? nil : day.date?.formatted(.dateTime.month(.abbreviated).day())
    }

    private func noteDate(_ note: Note) -> Text {
        if let expiration = store.trashExpirationDate(for: note.id) {
            Text("Deletes \(expiration, format: .dateTime.month(.abbreviated).day())")
        } else if store.scope == .daily, let day = store.dailyNoteDay(for: note.id), let date = day.date {
            if let relative = day.relativeTitle(to: today) {
                Text(relative)
            } else {
                Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
            }
        } else {
            Text(note.modified, format: .dateTime.month(.abbreviated).day().year())
        }
    }

    @ViewBuilder private func noteActions(_ note: Note) -> some View {
        let status = store.status(for: note.id)
        if status.deletedAt != nil {
            Button { restore(note) } label: { Lucide.label("Restore Note", "undo-2") }
            Button(role: .destructive) {
                noteRemoval = .permanentlyDelete(note)
            } label: {
                Lucide.label("Delete Permanently…", "trash")
            }
        } else {
            #if os(macOS)
            if let openMiniEditor {
                Button { openMiniEditor(note.id) } label: { Lucide.label("Mini Editor", "app-window") }
                Divider()
            }
            #endif
            if status == .active {
                if store.organizationLoadError == nil {
                    Menu {
                        Button {
                            store.moveNote(note.id, to: nil)
                        } label: {
                            Lucide.label(store.dailyNoteDay(for: note.id) == nil ? "Unfiled" : "No Folder",
                                         store.folderID(for: note.id) == nil ? "check" : "inbox")
                        }
                        ForEach(store.folders) { folder in
                            Button {
                                store.moveNote(note.id, to: folder.id)
                            } label: {
                                Lucide.label(store.folderPath(for: folder), store.folderID(for: note.id) == folder.id ? "check" : "folder")
                            }
                        }
                    } label: {
                        Lucide.label("Move to Folder", "folder")
                    }
                    Button { editTags(note) } label: { Lucide.label("Edit Tags…", "tag") }
                    if store.dailyNoteDay(for: note.id) != nil {
                        Button { changeDate(note) } label: { Lucide.label("Change Date…", "calendar-days") }
                    }
                    Divider()
                }
                Button {
                    performNoteAction { try store.archiveNote(note.id, sort: preferences.noteListSort) }
                } label: {
                    Lucide.label("Archive Note", "archive")
                }
            } else {
                Button { restore(note) } label: { Lucide.label("Unarchive Note", "undo-2") }
            }
            Button(role: .destructive) {
                noteRemoval = .moveToTrash(note)
            } label: {
                Lucide.label("Move to Trash", "trash")
            }
        }
    }

    private func restore(_ note: Note) {
        performNoteAction { try store.restoreNote(note.id, sort: preferences.noteListSort) }
    }

    private func browse(_ scope: NoteScope) {
        store.browse(scope, sort: preferences.noteListSort)
        compactColumn = .content
    }

    private func browseTag(_ tag: NoteTag) {
        browse(.tag(tag))
        if !compactNavigation { preferences.showsSidebar = true }
    }

    private func editTags(_ note: Note) {
        guard store.status(for: note.id) == .active else { return }
        tagsCandidate = note
    }

    private func changeDate(_ note: Note) {
        dateCandidate = note
    }

    // MARK: - Editor

    private static let dayFormat = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()

    private func headerTitle(for note: Note) -> String {
        guard let day = store.dailyNoteDay(for: note.id), let date = day.date, !day.isAutomaticTitle(note.title) else { return note.title }
        return "\(date.formatted(Self.dayFormat)) · \(note.title)"
    }

    private var editorPane: some View {
        editor
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .bar(edge: .bottom) {
                VStack(spacing: 0) {
                    if let id = store.selectedID, store.status(for: id) == .active {
                        NoteTagStrip(tags: store.tags(for: id), store: store, palette: palette, browse: browseTag) { tag in
                            performNoteAction { try store.setTags(store.tags(for: id).filter { $0 != tag }, for: id) }
                        } add: {
                            if let note = store.selectedNote { editTags(note) }
                        }
                    }
                    statusBar
                }
            }
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle(store.selectedNote.map(headerTitle) ?? store.scopeTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { editorToolbar }
            .onGeometryChange(for: NoteToolbarRoom.Fit.self) { .init(available: $0.size.width - 60) } action: { toolbarRoom.fit = $0 }
    }

    @ViewBuilder private var contentsPane: some View {
        if let note = store.selectedNote {
            let outline = outlines.outline(for: note.id)
            HeadingContentsView(outline: outline, palette: palette, writingDirection: preferences.writingDirection,
                                close: compactNavigation ? { showsCompactContents = false } : nil) { heading in
                showsCompactContents = false
                outline.jumpToHeading?(heading.location)
            }
        }
    }

    @ToolbarContentBuilder private var editorToolbar: some ToolbarContent {
        if compactNavigation {
            ToolbarItemGroup(placement: .primaryAction) {
                searchMenu
                if store.scope != .trash {
                    contentsToggle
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
            NoteToolbar(preferences: preferences, finder: finder, room: toolbarRoom, showsNoteTools: store.scope != .trash) {
                searchMenu
            }
            #if os(iOS)
            if store.scope != .trash {
                if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .primaryAction) }
                ToolbarItem(placement: .primaryAction) { contentsToggle }
            }
            #endif
        }
    }

    private var contentsToggle: some View {
        Toggle(isOn: showsContents) { Lucide.label("Table of Contents", "table-of-contents") }
            .disabled(store.selectedNote == nil)
            .keyboardShortcut(WritingShortcut.contents.keyboardShortcut)
            .help("Table of Contents")
    }

    private var searchMenu: some View {
        Menu {
            Button("Find in Note") { _ = performShortcut(.find) }
                .disabled(store.selectedNote == nil || store.scope == .trash)
                .keyboardShortcut(WritingShortcut.find.keyboardShortcut)
            Button("Search All Notes") { _ = performShortcut(.searchNotes) }
                .keyboardShortcut(WritingShortcut.searchNotes.keyboardShortcut)
            Button("Open Note by Title") { _ = performShortcut(.quickOpen) }
                .keyboardShortcut(WritingShortcut.quickOpen.keyboardShortcut)
        } label: {
            Lucide.label("Search Notes", "search-sparkles")
        }
        .menuIndicator(.hidden)
        .help("Search Notes")
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        switch shortcut {
        case .find:
            guard store.scope != .trash, let note = store.selectedNote else { return false }
            finder.open()
            finder.update(source: note.text)
        case .searchNotes: librarySearch = .allNotes
        case .quickOpen: librarySearch = .titles
        case .contents: showsContents.wrappedValue.toggle()
        default: return false
        }
        return true
    }

    private func openPendingSearchResult() {
        guard let (note, query) = pendingSearchResult else { return }
        pendingSearchResult = nil
        if query == nil { finder.close(restoreFocus: false) }
        store.openSearchResult(note, query: query)
    }

    private var settingsButton: some View {
        #if os(macOS)
        SettingsLink { settingsLabel }
        .buttonStyle(SurfaceButtonStyle(palette: browserPalette))
        #else
        Button { showsSettings = true } label: { settingsLabel }
        .buttonStyle(SurfaceButtonStyle(palette: browserPalette))
        #endif
    }

    private var settingsLabel: some View {
        Lucide.label("Settings", "settings")
            .font(.subheadline)
            .frame(maxWidth: .infinity, minHeight: minimumRowHeight, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
    }

    @ViewBuilder private var editor: some View {
        if store.scope == .trash {
            trashDetail
        } else if let note = store.selectedNote {
            NoteWritingSurface(
                source: note.text,
                imageDirectory: store.directory,
                preferences: preferences,
                outline: outlines.outline(for: note.id),
                headingRequest: store.headingRequest.flatMap { $0.noteID == note.id ? $0 : nil },
                openNoteLink: { file, heading in store.openNoteLink(file, heading: heading) },
                finder: finder, scrollsUnderBars: true,
                savedSelection: store.selections[note.id], onSelectionChange: { store.selections[note.id] = $0 },
                onShortcut: performShortcut
            ) { text in
                store.updateText(text, for: note.id)
            }
            .id(note.id)
        } else if store.scope == .archive {
            ContentUnavailableView {
                Lucide.label("No archived notes", "archive", size: 42)
            }
        } else {
            VStack(spacing: 12) {
                if store.scope != .all {
                    Text(store.scopeTitle)
                        .font(.headline)
                        .foregroundStyle(palette.secondary)
                }
                if store.scope == .daily {
                    Button { store.openDailyNote() } label: { Lucide.label(dailyNoteTitle, "calendar-plus") }
                        .disabled(store.organizationLoadError != nil)
                } else {
                    Button(action: store.createNote) { Lucide.label("New Note", "notebook-pen") }
                }
            }
        }
    }

    @ViewBuilder private var trashDetail: some View {
        if let note = store.selectedNote, let expiration = store.trashExpirationDate(for: note.id) {
            ContentUnavailableView {
                Lucide.label("Note in Trash", "trash", size: 42)
            } description: {
                Text("Scheduled for permanent deletion on \(expiration, format: .dateTime.month(.wide).day().year()).")
            } actions: {
                Button { restore(note) } label: { Lucide.label("Restore Note", "undo-2") }
                Button("Delete Permanently…", role: .destructive) { noteRemoval = .permanentlyDelete(note) }
            }
        } else {
            ContentUnavailableView {
                Lucide.label("Trash is empty", "trash", size: 42)
            } description: {
                Text("Deleted notes stay here for 30 days.")
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 6) {
            if let error = store.saveError {
                Lucide.label("Couldn’t save", "circle-exclamation-point", size: 13)
                    .help(error)
                Button("Retry", action: store.saveNow)
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accent)
            } else if let error = store.loadError {
                Lucide.label("Some notes couldn’t be opened", "circle-exclamation-point", size: 13)
                    .help(error)
            } else if let error = store.organizationLoadError {
                Lucide.label("Couldn’t open note organization", "circle-exclamation-point", size: 13)
                    .help(error)
            } else if let error = store.trashCleanupError {
                Lucide.label("Couldn’t remove expired notes", "circle-exclamation-point", size: 13)
                    .help(error)
                Button("Retry") { store.purgeExpiredTrash() }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accent)
            } else if store.scope != .trash, store.selectedNote != nil {
                Lucide.label(store.isSaving ? "Saving…" : "Saved", store.isSaving ? "ellipsis" : "check", size: 13)
            }

            Spacer()

            if store.scope != .trash, let note = store.selectedNote {
                if let date = store.dailyNoteDay(for: note.id)?.date {
                    Button {
                        changeDate(note)
                    } label: {
                        Label {
                            Text(date, format: Self.dayFormat)
                                .lineLimit(1)
                        } icon: {
                            Lucide.image("calendar-days", size: 13)
                        }
                        .padding(.horizontal, 6)
                        .frame(height: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .disabled(store.organizationLoadError != nil || store.status(for: note.id) != .active)
                    .help("Change Date")
                    .accessibilityHint("Changes the date of this daily note")
                }
                if store.organizationLoadError == nil, store.status(for: note.id) == .active {
                    Button {
                        editTags(note)
                    } label: {
                        Lucide.image("tag", size: 13)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .help("Edit Tags")
                    .accessibilityLabel("Edit Tags")
                }
                NoteStatisticsButton(note: note, palette: palette)
                    .id(note.id)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(palette.secondary)
        .padding(.horizontal, 19)
        .frame(height: 32)
    }
}

private struct NoteListWidth: ViewModifier {
    let preferences: EditorPreferences
    let allowsLibrary: Bool

    private var minimum: CGFloat {
        #if os(macOS)
        // Without the library, the window controls and the library button sit beside the note list's own buttons.
        if !preferences.showsLibrarySidebar || !allowsLibrary { return 228 }
        #endif
        return 200
    }

    func body(content: Content) -> some View {
        content.navigationSplitViewColumnWidth(min: minimum, ideal: max(minimum, preferences.initialNoteListWidth), max: 420)
    }
}

private struct BrowserColors: ViewModifier {
    let theme: EditorTheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.browserPalette.ink)
            .tint(theme.browserPalette.accent)
            .environment(\.colorScheme, theme.browserColorScheme ?? colorScheme)
    }
}

/// When the user last opened the table of contents. Not observed, because nothing on screen shows it.
@MainActor
private final class ContentsOpening {
    var date: Date?
}

/// Keeps the outline of the note on screen, so the editor and the table of contents share it.
@MainActor
private final class NoteOutlines {
    private var current: (id: UUID, outline: HeadingOutline)?

    func outline(for id: UUID) -> HeadingOutline {
        if let current, current.id == id { return current.outline }
        let outline = HeadingOutline()
        current = (id, outline)
        return outline
    }
}

// MARK: - Sidebar visibility

// These views read the sidebar preferences themselves. If the workspace read them, hiding the sidebars would update every
// column and the toolbar before the animation could start.

/// Reports whether the window has room for the table of contents beside the open sidebars.
private struct ContentsRoomReader: View {
    let preferences: EditorPreferences
    let width: CGFloat
    let onChange: (Bool) -> Void

    private var hasRoom: Bool {
        // While the contents are hidden with the sidebars, this stays the same, so they come back together.
        guard preferences.showsSidebar || preferences.hidesContents else { return width >= 580 }
        // Counts a library that is only hidden because the window is narrow. Otherwise the table of contents would take its
        // place the moment it closes.
        let library = preferences.showsLibrarySidebar ? preferences.librarySidebarWidth : 0
        return width >= 580 + preferences.noteListSidebarWidth + library
    }

    var body: some View {
        Color.clear.onChange(of: hasRoom, initial: true) { _, hasRoom in onChange(hasRoom) }
    }
}

private struct SidebarsToggle: View {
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

private struct NoteListToolbar<Items: View>: ToolbarContent {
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

#if os(macOS)
private struct SidebarButtonState: View {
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

private struct ColumnTitle: View {
    let title: String
    var icon: String?

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Lucide.image(icon).accessibilityHidden(true) }
            Text(title)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
        .font(.title3.weight(.semibold))
        .help(title)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }
}

/// Sits beside the toolbar buttons of the note list. When the library is closed, the window controls take that space and the
/// title moves below them.
private struct NoteListTitle: View {
    let store: NotesStore
    let preferences: EditorPreferences
    let allowsLibrary: Bool
    let animates: Bool

    private static let toolbarHeight: CGFloat = 52
    private static let buttonsWidth: CGFloat = 84

    private var icon: String? {
        switch store.scope {
        case .folder: "folder-open"
        case .tag(let tag): store.tagIcon(for: tag)
        default: nil
        }
    }

    var body: some View {
        // Hiding both sidebars keeps the title where it is while they slide away.
        let isInToolbar = preferences.showsLibrarySidebar && allowsLibrary
        ColumnTitle(title: store.scopeTitle, icon: icon)
            .padding(.trailing, isInToolbar ? Self.buttonsWidth : 0)
            .padding(.bottom, isInToolbar ? 0 : 4)
            .frame(height: isInToolbar ? Self.toolbarHeight : nil)
            .padding(.top, isInToolbar ? -Self.toolbarHeight : 0)
            .animation(animates ? .easeInOut(duration: 0.25) : nil, value: isInToolbar)
            // The button beside the editor moves over the title when the sidebars close.
            .opacity(preferences.showsSidebar ? 1 : 0)
            .animation(animates ? .easeOut(duration: 0.1) : nil, value: preferences.showsSidebar)
    }
}

private struct SidebarColumns: View {
    let preferences: EditorPreferences
    let allowsLibrary: Bool
    let animates: Bool
    let progress: SplitColumnCollapser.Progress

    var body: some View {
        SplitColumnCollapser(
            columns: .init(showsFirst: preferences.showsSidebar && preferences.showsLibrarySidebar && allowsLibrary,
                           showsSecond: preferences.showsSidebar),
            savedWidths: .init(first: max(170, preferences.librarySidebarWidth), second: max(200, preferences.noteListSidebarWidth)),
            animates: animates,
            progress: progress
        ) { widths in
            if abs(preferences.librarySidebarWidth - widths.first) > 1 { preferences.librarySidebarWidth = widths.first }
            if abs(preferences.noteListSidebarWidth - widths.second) > 1 { preferences.noteListSidebarWidth = widths.second }
        }
    }
}
#endif
