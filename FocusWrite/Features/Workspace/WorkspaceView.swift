import SwiftUI

/// The main window: the library, the note list, the editor and the table of contents.
struct WorkspaceView: View {
    @State private var model: WorkspaceViewModel
    #if os(macOS)
    @Binding var showsFontPicker: Bool
    private let openMiniEditor: ((UUID) -> Void)?
    #else
    @State private var showsSettings = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if os(macOS)
    init(store: NotesStore, preferences: EditorPreferences, showsFontPicker: Binding<Bool>, openMiniEditor: ((UUID) -> Void)?) {
        _model = State(initialValue: WorkspaceViewModel(store: store, preferences: preferences))
        _showsFontPicker = showsFontPicker
        self.openMiniEditor = openMiniEditor
    }
    #else
    init(store: NotesStore, preferences: EditorPreferences) {
        _model = State(initialValue: WorkspaceViewModel(store: store, preferences: preferences))
    }
    #endif

    private var isCompact: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }

    private var store: NotesStore { model.store }
    private var preferences: EditorPreferences { model.preferences }
    private var theme: EditorTheme { preferences.theme }
    private var palette: EditorPalette { theme.palette }
    private var browserPalette: EditorPalette { theme.browserPalette }

    /// Lamplight pairs a light editor with dark sidebars.
    private var hasContrastingSidebars: Bool { theme.browserColorScheme != theme.colorScheme }

    var body: some View {
        columns
            .modifier(WorkspaceEvents(model: model))
            .noteActionAlerts(model.actions)
    }

    // MARK: - Columns

    private var columns: some View {
        @Bindable var model = model
        @Bindable var actions = model.actions
        return NavigationSplitView(columnVisibility: Binding {
            model.columnVisibility
        } set: { visibility in
            model.setColumnVisibility(visibility, isCompact: isCompact)
        }, preferredCompactColumn: $actions.compactColumn) {
            libraryPane
                .navigationSplitViewColumnWidth(min: 170, ideal: max(170, preferences.initialLibraryWidth), max: 340)
        } content: {
            noteListPane
                .modifier(NoteListWidth(preferences: preferences, allowsLibrary: model.allowsLibrary))
        } detail: {
            editorPane
                // Small enough for the note list and the table of contents to fit beside it in the smallest window.
                .navigationSplitViewColumnWidth(min: 220, ideal: 640)
        }
        .navigationSplitViewStyle(.balanced)
        // Outside the split view, the table of contents gets its own part of the toolbar, so the note's buttons stay above the note.
        .inspector(isPresented: Binding {
            model.showsContents(isCompact: isCompact)
        } set: { shows in
            model.systemDidChangeContents(shows, isCompact: isCompact)
        }) {
            contentsPane
                .foregroundStyle(palette.ink)
                .tint(palette.accent)
                .inspectorColumnWidth(min: 180, ideal: 216, max: max(216, min(320, model.width - 600)))
                #if os(macOS)
                .toolbar {
                    if !model.editor.isInTrash {
                        if #available(macOS 26, *) {
                            ToolbarSpacer(.flexible, placement: .primaryAction)
                        }
                        ToolbarItem(placement: .primaryAction) { ContentsToggle(model: model, isCompact: isCompact) }
                    }
                }
                #endif
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.widthDidChange($0) }
        .background {
            ContentsRoomReader(preferences: preferences, width: model.width, onChange: model.roomForContentsDidChange)
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        #if os(macOS)
        // The sidebar's glass takes its color from the window behind it.
        .containerBackground(browserPalette.paper, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .sheet(isPresented: $showsFontPicker) {
            FontPicker(preferences: preferences)
        }
        #else
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: preferences)
        }
        #endif
        .sheet(item: $actions.noteWithOpenTags) { note in
            NoteTagEditor(store: store, note: note, palette: palette)
                .closesOnOutsideClick()
        }
        .sheet(item: $actions.noteWithOpenDate) { note in
            DailyNoteDateEditor(store: store, note: note, palette: palette)
        }
        .sheet(item: $model.librarySearch, onDismiss: model.searchDidClose) { mode in
            NoteLibrarySearchView(store: store, mode: mode, palette: palette, select: model.openAfterSearch)
                .closesOnOutsideClick()
        }
        .preferredColorScheme(theme.colorScheme)
        #if os(macOS)
        .background {
            SidebarButtonState(preferences: preferences, hasContrastingSidebars: hasContrastingSidebars, allowsLibrary: model.allowsLibrary)
        }
        #endif
    }

    private var libraryPane: some View {
        LibraryView(model: model.library, palette: browserPalette) {
            #if os(macOS)
            SettingsLink { settingsLabel }
                .buttonStyle(SurfaceButtonStyle(palette: browserPalette))
            #else
            Button { showsSettings = true } label: { settingsLabel }
                .buttonStyle(SurfaceButtonStyle(palette: browserPalette))
            #endif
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
        .modifier(BrowserColors(theme: theme))
    }

    private var settingsLabel: some View {
        #if os(macOS)
        let minimumHeight: CGFloat = 28
        #else
        let minimumHeight: CGFloat = 44
        #endif
        return Lucide.label("Settings", "settings")
            .font(.subheadline)
            .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
    }

    private var noteListPane: some View {
        #if os(macOS)
        let openMiniEditor = openMiniEditor
        #else
        let openMiniEditor: ((UUID) -> Void)? = nil
        #endif
        return NoteListView(model: model.noteList, palette: browserPalette, openMiniEditor: openMiniEditor)
            .navigationTitle(model.noteList.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(macOS)
            .columnHeader {
                NoteListTitle(store: store, preferences: preferences, allowsLibrary: model.allowsLibrary, animates: !reduceMotion)
            }
            .background {
                if model.width > 0 {
                    SidebarColumns(preferences: preferences, allowsLibrary: model.allowsLibrary, animates: !reduceMotion,
                                   progress: model.columnProgress)
                }
            }
            .toolbar(removing: .title)
            #endif
            .background(browserPalette.paper.ignoresSafeArea())
            .modifier(BrowserColors(theme: theme))
            .toolbar {
                NoteListToolbar(preferences: preferences, isCompact: isCompact) {
                    NoteListButtons(model: model.noteList, preferences: preferences)
                }
            }
    }

    private var editorPane: some View {
        NoteEditorView(model: model.editor, preferences: preferences) { tag in
            model.browse(tag, isCompact: isCompact)
        } onShortcut: { shortcut in
            model.perform(shortcut, isCompact: isCompact)
        }
        .navigationTitle(model.editor.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { WorkspaceToolbar(model: model, isCompact: isCompact) }
    }

    @ViewBuilder private var contentsPane: some View {
        if let note = model.editor.note {
            let outline = model.editor.outline(for: note)
            HeadingContentsView(outline: outline, palette: palette, writingDirection: preferences.writingDirection,
                                close: isCompact ? { model.closeCompactContents() } : nil) { heading in
                model.closeCompactContents()
                outline.jumpToHeading?(heading.location)
            }
        }
    }
}

/// Tells the workspace about changes that come from elsewhere.
private struct WorkspaceEvents: ViewModifier {
    let model: WorkspaceViewModel
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: model.hasRoomForLibrary) { _, _ in model.roomForLibraryDidChange() }
            .onChange(of: model.preferences.hidesContents) { _, hides in
                if !hides { model.contentsDidReturn() }
            }
            .onChange(of: scenePhase) { _, phase in model.scenePhaseDidChange(phase) }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
                model.actions.updateToday()
            }
            .onChange(of: model.store.selectedID) { _, _ in model.selectionDidChange() }
            .onChange(of: model.store.findRequest, initial: true) { _, _ in model.editor.showRequestedMatches() }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                model.store.saveNow()
            }
            #endif
            .onDisappear { model.store.saveNow() }
    }
}
