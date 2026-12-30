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
    @State private var browserSheet: BrowserSheet?
    @State private var browserPath: [BrowserPage] = []
    @State private var showsContentsSheet = false
    @State private var finder = NoteFindSession()
    @State private var librarySearch: NoteLibrarySearchMode?
    @State private var pendingSearchResult: (Note, String?)?
    @State private var tagsCandidate: Note?
    @State private var today = DailyNoteDay()
    @State private var pendingTagsCandidate: Note?
    @State private var dateCandidate: Note?
    @State private var pendingDateCandidate: Note?
    @State private var sidebarResize: SidebarResize?
    @GestureState private var draggingSidebar: Sidebar?
    #if os(iOS)
    @State private var showsSettings = false
    @State private var opensSettingsOnDismiss = false
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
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

    private enum BrowserLayout {
        case columns, noteList, sheet
    }

    private enum Sidebar: String {
        case library = "Library"
        case notes = "Notes"

        var minimumWidth: CGFloat { self == .library ? 150 : 192 }
    }

    private struct SidebarWidths {
        var library: CGFloat = 0
        var notes: CGFloat = 0

        subscript(sidebar: Sidebar) -> CGFloat {
            get { sidebar == .library ? library : notes }
            set {
                switch sidebar {
                case .library: library = newValue
                case .notes: notes = newValue
                }
            }
        }
    }

    private struct SidebarResize {
        let sidebar: Sidebar
        let startWidth: CGFloat
        var widths: SidebarWidths
        var isCollapsed = false
    }

    private enum BrowserSheet: String, Identifiable {
        case library, navigation
        var id: Self { self }
    }

    private enum BrowserPage: Hashable {
        case notes
    }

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

    private let minimumEditorWidth: CGFloat = 340
    private let sidebarCollapseWidth: CGFloat = 20
    private let noteHeaderSpacing: CGFloat = 4
    private let noteRowSpacing: CGFloat = 3
    private let dividerWidth: CGFloat = 1
    private let headerHeight: CGFloat = 52
    #if os(macOS)
    private let windowControlsInset: CGFloat = 80
    #endif

    private func browserLayout(for width: CGFloat) -> BrowserLayout {
        if compactNavigation || width < 610 { return .sheet }
        return width >= 820 ? .columns : .noteList
    }

    private var toolSize: CGSize {
        #if os(macOS)
        CGSize(width: 30, height: 28)
        #else
        CGSize(width: 42, height: 44)
        #endif
    }

    private var resizeHandleWidth: CGFloat {
        #if os(macOS)
        10
        #else
        20
        #endif
    }

    private var collapsedSidebar: Sidebar? {
        guard let sidebarResize, sidebarResize.isCollapsed else { return nil }
        return sidebarResize.sidebar
    }

    var body: some View {
        noteActionAlerts(for: workspace, isActive: browserSheet == nil)
    }

    private var workspace: some View {
        GeometryReader { geometry in
            let layout = browserLayout(for: geometry.size.width)
            let notesEnabled = preferences.showsSidebar && layout != .sheet
            let libraryEnabled = notesEnabled && preferences.showsLibrarySidebar && layout == .columns
            let showsNotes = notesEnabled && collapsedSidebar != .notes
            let showsLibrary = libraryEnabled && showsNotes && collapsedSidebar != .library
            let libraryButtonSpace = toolSize.width + noteHeaderSpacing
            let notesHeaderExtra = libraryEnabled ? 0 : libraryButtonSpace
            let dividerSpace = dividerWidth * (libraryEnabled ? 2 : 1)
            let sidebarBudget = geometry.size.width - minimumEditorWidth - dividerSpace
            let widths = displayedSidebarWidths(budget: sidebarBudget, showsLibrary: libraryEnabled,
                                                showsNotes: notesEnabled, notesHeaderExtra: notesHeaderExtra)
            let notesWidth = widths.notes + (libraryEnabled && collapsedSidebar == .library ? libraryButtonSpace : 0)
            let librarySpace = showsLibrary ? widths.library + dividerWidth : 0
            let notesSpace = showsNotes ? notesWidth + dividerWidth : 0
            let editorWidth = geometry.size.width - librarySpace - notesSpace
            let usesInlineContents = layout != .sheet && editorWidth >= 580
            ZStack(alignment: .leading) {
                VStack(spacing: 0) {
                    toolbar(layout: layout, showsNotes: showsNotes, usesInlineContents: usesInlineContents)
                    if let id = store.selectedID, store.status(for: id) == .active {
                        let tags = store.tags(for: id)
                        if !tags.isEmpty {
                            NoteTagStrip(tags: tags, store: store, palette: palette) { tag in browseTag(tag, layout: layout) }
                        }
                    }
                    editor(usesInlineContents: usesInlineContents)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    statusBar
                }
                .background(palette.paper)
                // Lay out the text at its final width while the sidebars slide.
                .frame(width: editorWidth)
                .transaction { $0.animation = nil }
                .frame(maxWidth: .infinity)
                .offset(x: (librarySpace + notesSpace) / 2)

                HStack(spacing: 0) {
                    if layout == .columns {
                        sidebar(width: libraryEnabled ? widths.library : preferences.librarySidebarWidth, isVisible: showsLibrary) {
                            libraryPane(browse: browse)
                        }
                    }
                    if layout != .sheet {
                        sidebar(width: notesEnabled ? notesWidth : preferences.noteListSidebarWidth + notesHeaderExtra,
                                isVisible: showsNotes) {
                            noteListPane(layout: layout, showsLibrary: showsLibrary)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, alignment: .leading)
            .clipped()
            .overlay(alignment: .leading) {
                ZStack(alignment: .leading) {
                    // Keep the handle mounted until a drag finishes so reversing can reopen the sidebar.
                    if libraryEnabled {
                        sidebarResizeHandle(.library, widths: widths, extraWidth: 0, maximumWidth: sidebarBudget - widths.notes,
                                            isVisible: showsLibrary)
                            .offset(x: widths.library + (dividerWidth - resizeHandleWidth) / 2)
                    }
                    if notesEnabled {
                        let edge = showsNotes ? librarySpace + notesSpace : widths.library + widths.notes + dividerSpace
                        sidebarResizeHandle(.notes, widths: widths, extraWidth: notesHeaderExtra,
                                            maximumWidth: sidebarBudget - widths.library, isVisible: showsNotes)
                            .offset(x: edge - (resizeHandleWidth + dividerWidth) / 2)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: preferences.showsSidebar)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: preferences.showsLibrarySidebar)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: collapsedSidebar)
            .onChange(of: draggingSidebar) { _, sidebar in
                if sidebar == nil { sidebarResize = nil }
            }
            .onChange(of: geometry.size.width) { _, _ in sidebarResize = nil }
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        #if os(macOS)
        .ignoresSafeArea(.container, edges: .top)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            store.saveNow()
        }
        #endif
        .background(palette.paper.ignoresSafeArea())
        #if os(macOS)
        .sheet(isPresented: $showsFontPicker) {
            FontPicker(preferences: preferences)
        }
        #endif
        .sheet(item: $browserSheet, onDismiss: browserDidDismiss) { sheet in
            noteActionAlerts(for: browser(sheet))
                .foregroundStyle(browserPalette.ink)
                .tint(browserPalette.accent)
                .preferredColorScheme(preferences.theme.browserColorScheme)
        }
        #if os(iOS)
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: preferences)
        }
        #endif
        .sheet(item: $tagsCandidate) { note in
            NoteTagEditor(store: store, note: note, palette: palette)
        }
        .sheet(item: $dateCandidate) { note in
            DailyNoteDateEditor(store: store, note: note, palette: palette)
        }
        .sheet(item: $librarySearch, onDismiss: openPendingSearchResult) { mode in
            NoteLibrarySearchView(notes: store.activeNotes, mode: mode, palette: palette) { note, query in
                pendingSearchResult = (note, query)
            }
        }
        .preferredColorScheme(preferences.theme.colorScheme)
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
            showsContentsSheet = false
            if store.findRequest?.noteID != store.selectedID { finder.close(restoreFocus: false) }
        }
        .onChange(of: store.findRequest, initial: true) { _, request in
            guard let request, let note = store.selectedNote, note.id == request.noteID else { return }
            finder.open(query: request.query)
            finder.update(source: note.text, reset: true)
        }
        .onDisappear { store.saveNow() }
    }

    private func displayedSidebarWidths(
        budget: CGFloat, showsLibrary: Bool, showsNotes: Bool, notesHeaderExtra: CGFloat
    ) -> SidebarWidths {
        guard showsNotes else { return SidebarWidths() }
        let preferred = sidebarResize?.widths ?? SidebarWidths(
            library: preferences.librarySidebarWidth, notes: preferences.noteListSidebarWidth + notesHeaderExtra
        )
        let notesMinimum = Sidebar.notes.minimumWidth + notesHeaderExtra
        let library = showsLibrary ? max(Sidebar.library.minimumWidth, min(preferred.library, budget - notesMinimum)) : 0
        let notes = max(notesMinimum, min(preferred.notes, budget - library))
        return SidebarWidths(library: library, notes: notes)
    }

    private func sidebarResizeHandle(
        _ sidebar: Sidebar, widths: SidebarWidths, extraWidth: CGFloat, maximumWidth: CGFloat, isVisible: Bool
    ) -> some View {
        let width = widths[sidebar]
        let minimum = sidebar.minimumWidth + extraWidth
        let limits = minimum...max(minimum, maximumWidth)
        return Color.clear
            .frame(width: resizeHandleWidth)
            .frame(maxHeight: .infinity)
            .overlay {
                if isVisible && draggingSidebar == sidebar {
                    Rectangle().fill(browserPalette.accent).frame(width: dividerWidth)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .updating($draggingSidebar) { _, dragging, _ in dragging = sidebar }
                .onChanged { value in
                    guard preferences.showsSidebar, sidebar != .library || preferences.showsLibrarySidebar else { return }
                    let resize = sidebarResize ?? SidebarResize(sidebar: sidebar, startWidth: width, widths: widths)
                    guard resize.sidebar == sidebar else { return }
                    resizeSidebar(resize, translation: value.translation.width, limits: limits, extraWidth: extraWidth)
                }
                .onEnded { value in
                    guard let resize = sidebarResize, resize.sidebar == sidebar else { return }
                    resizeSidebar(resize, translation: value.translation.width, limits: limits, extraWidth: extraWidth, finished: true)
                })
            #if os(macOS)
            .pointerStyle(.columnResize)
            #endif
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(sidebar.rawValue) Sidebar Width")
            .accessibilityValue("\(Int(width.rounded())) points")
            .accessibilityAdjustableAction { direction in
                let newWidth: CGFloat
                switch direction {
                case .increment: newWidth = min(limits.upperBound, width + 12)
                case .decrement: newWidth = max(limits.lowerBound, width - 12)
                @unknown default: return
                }
                if newWidth != width { saveSidebarWidth(newWidth - extraWidth, for: sidebar) }
            }
            .accessibilityHidden(!isVisible)
            .allowsHitTesting(isVisible || draggingSidebar == sidebar)
    }

    private func resizeSidebar(
        _ resize: SidebarResize, translation: CGFloat, limits: ClosedRange<CGFloat>, extraWidth: CGFloat, finished: Bool = false
    ) {
        let proposedWidth = resize.startWidth + translation
        let isCollapsed = proposedWidth <= sidebarCollapseWidth
        let width = min(limits.upperBound, max(limits.lowerBound, proposedWidth.rounded()))
        if finished {
            if isCollapsed {
                switch resize.sidebar {
                case .library: preferences.showsLibrarySidebar = false
                case .notes: preferences.showsSidebar = false
                }
            } else if width != resize.startWidth {
                saveSidebarWidth(width - extraWidth, for: resize.sidebar)
            }
            sidebarResize = nil
        } else {
            var resize = resize
            resize.widths[resize.sidebar] = width
            resize.isCollapsed = isCollapsed
            sidebarResize = resize
        }
    }

    private func saveSidebarWidth(_ width: CGFloat, for sidebar: Sidebar) {
        switch sidebar {
        case .library: preferences.librarySidebarWidth = width
        case .notes: preferences.noteListSidebarWidth = width
        }
    }

    private func sidebar<Content: View>(width: CGFloat, isVisible: Bool, @ViewBuilder content: () -> Content) -> some View {
        let paneWidth = width + dividerWidth
        return HStack(spacing: 0) {
            content().frame(width: width)
            Rectangle().fill(browserPalette.rule).frame(width: dividerWidth)
        }
        .foregroundStyle(browserPalette.ink)
        .tint(browserPalette.accent)
        .environment(\.colorScheme, preferences.theme.browserColorScheme ?? colorScheme)
        .offset(x: isVisible ? 0 : -paneWidth)
        .frame(width: isVisible ? paneWidth : 0, alignment: .leading)
        .clipped()
        .allowsHitTesting(isVisible)
        .accessibilityHidden(!isVisible)
    }

    private func libraryPane(close: (() -> Void)? = nil, browse: @escaping (NoteScope) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                paneTitle("Library")
                Spacer(minLength: 0)
                if let close {
                    toolButton("Close Library", icon: "x", palette: browserPalette, action: close)
                        .keyboardShortcut(.cancelAction)
                } else {
                    toolButton("Hide Library Sidebar", icon: "panel-left-close", palette: browserPalette) {
                        preferences.showsLibrarySidebar = false
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: toolSize.height)
            .padding(.top, close == nil ? libraryTopPadding : 14)
            libraryContent(browse: browse)
        }
        .background(browserPalette.sidebar)
    }

    private var libraryTopPadding: CGFloat {
        #if os(macOS)
        44
        #else
        14
        #endif
    }

    private func libraryContent(browse: @escaping (NoteScope) -> Void) -> some View {
        NoteBrowserSections(store: store, palette: browserPalette, browse: browse, selectNewFolder: { id in
            self.browse(.folder(id))
        }) {
            settingsButton
        }
    }

    private func headerRule(_ palette: EditorPalette) -> some View {
        Rectangle().fill(palette.rule).frame(height: dividerWidth)
    }

    private func noteListPane(layout: BrowserLayout, showsLibrary: Bool) -> some View {
        let heading = noteListHeading
        return VStack(spacing: 0) {
            HStack(spacing: noteHeaderSpacing) {
                if !showsLibrary {
                    toolButton(layout == .columns ? "Show Library Sidebar" : "Show Library",
                               icon: "panel-left-open", palette: browserPalette) {
                        if layout == .columns {
                            preferences.showsLibrarySidebar = true
                        } else {
                            browserSheet = .library
                        }
                    }
                }
                paneTitle(heading.title, icon: heading.icon)
                    .lineLimit(1)
                    .help(store.scopeTitle)
                Spacer(minLength: 0)
                noteListOptions
                noteListAction
            }
            #if os(macOS)
            .padding(.leading, showsLibrary ? 12 : windowControlsInset)
            #else
            .padding(.leading, 12)
            #endif
            .padding(.trailing, 12)
            .frame(height: headerHeight)
            .overlay(alignment: .bottom) { headerRule(browserPalette) }
            noteList
        }
        .background(browserPalette.paper)
    }

    private var noteListHeading: (title: String, icon: String?) {
        switch store.scope {
        case .folder: (store.scopeTitle, "folder-open")
        case .tag(let tag): (tag.path, store.tagIcon(for: tag))
        default: (store.scopeTitle, nil)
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

    private func noteActionAlerts(for content: some View, isActive: Bool = true) -> some View {
        content
            .alert((noteRemoval?.title ?? "Delete Note") + "?", isPresented: Binding(
                get: { isActive && noteRemoval != nil },
                set: { if isActive, !$0 { noteRemoval = nil } }
            ), presenting: noteRemoval) { removal in
                Button(removal.title, role: .destructive) { confirmRemoval(removal) }
                Button("Cancel", role: .cancel) {}
            } message: { removal in
                removal.message
            }
            .alert("Couldn’t Update Note", isPresented: Binding(
                get: { isActive && noteActionError != nil },
                set: { if isActive, !$0 { noteActionError = nil } }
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

    private func paneTitle(_ title: String, icon: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let icon {
                Lucide.image(icon)
                    .foregroundStyle(browserPalette.ink)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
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
            WorkspaceMenuIcon(name: "layout-list", size: toolSize, color: browserPalette.ink)
        }
        #if os(macOS)
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        #endif
        .fixedSize()
        .help("Note List Options")
        .accessibilityLabel("Note List Options")
    }

    private var newNoteButton: some View {
        toolButton("New Note", icon: "notebook-pen", palette: browserPalette) {
            store.createNote()
            browserSheet = nil
        }
    }

    private var dailyNoteTitle: String {
        store.dailyNoteID(for: today) == nil ? "New Daily Note" : "Open Today’s Note"
    }

    @ViewBuilder private var noteListAction: some View {
        if store.scope == .trash {
            toolButton("Empty Trash", icon: "trash", palette: browserPalette) {
                noteRemoval = .emptyTrash(store.visibleNotes.map(\.id))
            }
            .disabled(store.visibleNotes.isEmpty)
        } else if store.scope == .daily {
            toolButton(dailyNoteTitle, icon: "calendar-plus", palette: browserPalette) {
                store.openDailyNote()
                browserSheet = nil
            }
            .disabled(store.organizationLoadError != nil)
        } else {
            newNoteButton
        }
    }

    @ViewBuilder
    private func browser(_ sheet: BrowserSheet) -> some View {
        switch sheet {
        case .library:
            libraryPane(close: { browserSheet = nil }) { scope in
                browse(scope)
                browserSheet = nil
            }
            #if os(macOS)
            .frame(width: 310, height: 420)
            #endif
        case .navigation:
            NavigationStack(path: $browserPath) {
                libraryContent { scope in
                    browse(scope)
                    browserPath = [.notes]
                }
                .background(browserPalette.sidebar)
                .navigationTitle("Library")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        closeBrowserButton
                    }
                }
                .navigationDestination(for: BrowserPage.self) { _ in
                    noteList
                        .background(browserPalette.paper)
                        .navigationTitle(store.scopeTitle)
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItemGroup(placement: .primaryAction) {
                                noteListOptions
                                noteListAction
                                closeBrowserButton
                            }
                        }
                }
            }
            #if os(macOS)
            .frame(width: 380, height: 430)
            #endif
        }
    }

    private var closeBrowserButton: some View {
        toolButton("Close Notes Browser", icon: "x", palette: browserPalette) { browserSheet = nil }
            .keyboardShortcut(.cancelAction)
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
            browserSheet = nil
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
    }

    private func browseTag(_ tag: NoteTag, layout: BrowserLayout) {
        browse(.tag(tag))
        if layout == .sheet { showCompactNoteList() }
        else { preferences.showsSidebar = true }
    }

    private func showCompactNoteList() {
        browserPath = [.notes]
        browserSheet = .navigation
    }

    private func editTags(_ note: Note) {
        guard store.status(for: note.id) == .active else { return }
        if browserSheet != nil {
            pendingTagsCandidate = note
            browserSheet = nil
            return
        }
        tagsCandidate = note
    }

    private func changeDate(_ note: Note) {
        if browserSheet != nil {
            pendingDateCandidate = note
            browserSheet = nil
            return
        }
        dateCandidate = note
    }

    private func browserDidDismiss() {
        if let pendingDateCandidate {
            dateCandidate = pendingDateCandidate
            self.pendingDateCandidate = nil
        }
        if let pendingTagsCandidate {
            tagsCandidate = pendingTagsCandidate
            self.pendingTagsCandidate = nil
        }
        #if os(iOS)
        if opensSettingsOnDismiss {
            opensSettingsOnDismiss = false
            showsSettings = true
        }
        #endif
    }

    private static let dayFormat = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()

    private func headerTitle(for note: Note) -> String {
        guard let day = store.dailyNoteDay(for: note.id), let date = day.date, !day.isAutomaticTitle(note.title) else { return note.title }
        return "\(date.formatted(Self.dayFormat)) · \(note.title)"
    }

    private func toolbar(layout: BrowserLayout, showsNotes: Bool, usesInlineContents: Bool) -> some View {
        let isCompact = layout == .sheet
        return HStack(spacing: isCompact ? 3 : 6) {
            if isCompact {
                toolButton("Browse Notes", icon: "panel-left") { showCompactNoteList() }
            } else {
                toolButton(showsNotes ? "Hide Sidebars" : "Show Sidebars",
                           icon: showsNotes ? "expand" : "shrink", isActive: !showsNotes) {
                    if !showsNotes { preferences.showsLibrarySidebar = true }
                    preferences.showsSidebar = !showsNotes
                }
            }

            if let note = store.selectedNote {
                // Without room for both, keep the title. The status bar also shows the day.
                ViewThatFits(in: .horizontal) {
                    Text(headerTitle(for: note))
                    Text(note.title)
                }
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(palette.secondary)
                .padding(.leading, 4)
                .layoutPriority(1)
            }

            #if os(macOS)
            Color.clear
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
                .accessibilityHidden(true)
            #else
            Spacer(minLength: 0)
            #endif

            searchMenu
            if store.scope != .trash {
                widthMenu
                if !isCompact {
                    Rectangle()
                        .fill(palette.rule)
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 3)
                }

                toolButton("Paragraph Focus", icon: "focus", isActive: preferences.dimsParagraphs) {
                    preferences.dimsParagraphs.toggle()
                }
                toolButton("Typewriter Mode", isActive: preferences.typewriterMode, palette: palette) {
                    preferences.typewriterMode.toggle()
                } icon: {
                    TypewriterIcon()
                        .stroke(style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round))
                        .frame(width: 17, height: 17)
                }
                let showsContents = usesInlineContents && preferences.showsContents
                toolButton(showsContents ? "Hide Table of Contents" : "Show Table of Contents",
                           icon: "panel-right", isActive: showsContents) {
                    if usesInlineContents {
                        preferences.showsContents.toggle()
                    } else {
                        showsContentsSheet = true
                    }
                }
                .disabled(store.selectedNote == nil)
                .keyboardShortcut(WritingShortcut.contents.keyboardShortcut)
            }
        }
        .frame(height: headerHeight)
        #if os(macOS)
        .padding(.leading, showsNotes ? 16 : windowControlsInset)
        #else
        .padding(.leading, isCompact ? 8 : 14)
        #endif
        .padding(.trailing, isCompact ? 8 : 15)
        .overlay(alignment: .bottom) { headerRule(palette) }
        #if os(macOS)
        .background {
            palette.paper.gesture(WindowDragGesture())
        }
        #endif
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
            WorkspaceMenuIcon(name: "search-sparkles", size: toolSize, color: palette.ink)
        }
        #if os(macOS)
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        #endif
        .fixedSize()
        .accessibilityLabel("Search Notes")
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
        Button {
            if browserSheet == nil {
                showsSettings = true
            } else {
                opensSettingsOnDismiss = true
                browserSheet = nil
            }
        } label: {
            settingsLabel
        }
        .buttonStyle(SurfaceButtonStyle(palette: browserPalette))
        #endif
    }

    private var settingsLabel: some View {
        Lucide.label("Settings", "settings")
            .font(.subheadline)
            .frame(maxWidth: .infinity, minHeight: toolSize.height, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
    }

    private var widthMenu: some View {
        Menu {
            Picker("Writing Width", selection: $preferences.width) {
                ForEach(WritingWidth.allCases) { width in
                    Text(width.rawValue).tag(width)
                }
            }
            .pickerStyle(.inline)
        } label: {
            WorkspaceMenuIcon(name: "ruler-dimension-line", size: toolSize, color: palette.ink)
        }
        #if os(macOS)
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        #endif
        .fixedSize()
        .help("Writing Width")
        .accessibilityLabel("Writing Width")
        .accessibilityValue(preferences.width.rawValue)
    }

    @ViewBuilder
    private func editor(usesInlineContents: Bool) -> some View {
        if store.scope == .trash {
            trashDetail
        } else if let note = store.selectedNote {
            OutlinedWritingSurface(
                source: note.text,
                imageDirectory: store.directory,
                preferences: preferences,
                usesInlineContents: usesInlineContents,
                showsContentsSheet: $showsContentsSheet,
                headingRequest: store.headingRequest.flatMap { $0.noteID == note.id ? $0 : nil },
                openNoteLink: { file, heading in store.openNoteLink(file, heading: heading) },
                finder: finder, onShortcut: performShortcut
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
        .overlay(alignment: .top) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
    }

    private func toolButton(
        _ title: String, icon: String, isActive: Bool? = nil, palette: EditorPalette? = nil, action: @escaping () -> Void
    ) -> some View {
        toolButton(title, isActive: isActive, palette: palette ?? self.palette, action: action) {
            Lucide.image(icon)
        }
    }

    private func toolButton<Icon: View>(
        _ title: String, isActive: Bool?, palette: EditorPalette, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            icon()
                .foregroundStyle(isActive == true ? palette.accent : palette.ink)
                .frame(width: toolSize.width, height: toolSize.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: isActive == true))
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive == true ? .isSelected : [])
    }
}

private struct WorkspaceMenuIcon: View {
    let name: String
    let size: CGSize
    let color: Color
    @Environment(\.self) private var environment

    var body: some View {
        // Native menu labels can display the source pixels of a custom template image.
        Lucide.image(name, tint: color.resolve(in: environment).cgColor)
            .frame(width: size.width, height: size.height)
    }
}

private struct TypewriterIcon: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 18
        let transform = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: rect.midX - 9 * scale, y: rect.midY - 9 * scale))
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 7))
        path.addLine(to: CGPoint(x: 5, y: 1.5))
        path.addLine(to: CGPoint(x: 13, y: 1.5))
        path.addLine(to: CGPoint(x: 13, y: 7))
        path.move(to: CGPoint(x: 7, y: 4))
        path.addLine(to: CGPoint(x: 11, y: 4))
        path.addRoundedRect(in: CGRect(x: 1.5, y: 7, width: 15, height: 9.5), cornerSize: CGSize(width: 2, height: 2))
        for x in [5, 9, 13] {
            path.move(to: CGPoint(x: Double(x), y: 10.5))
            path.addLine(to: CGPoint(x: Double(x) + 0.6, y: 10.5))
        }
        path.move(to: CGPoint(x: 6, y: 13.5))
        path.addLine(to: CGPoint(x: 12, y: 13.5))
        return path.applying(transform)
    }
}

struct SurfaceButtonStyle: ButtonStyle {
    let palette: EditorPalette
    var isActive = false
    var highlightVerticalOutset: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive || configuration.isPressed ? palette.selected : .clear)
                    .padding(.vertical, -highlightVerticalOutset)
            }
    }
}

