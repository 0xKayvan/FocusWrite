#if os(macOS)
import AppKit
import Carbon.HIToolbox
import Observation
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class DesktopController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store: NotesStore
    let preferences: EditorPreferences

    var hidesDockIcon: Bool {
        didSet {
            defaults.set(hidesDockIcon, forKey: "hidesDockIcon")
            if hasLaunched { updateDockIcon() }
        }
    }
    var hidesMenuBarIcon: Bool {
        didSet {
            defaults.set(hidesMenuBarIcon, forKey: "hidesMenuBarIcon")
            if hasLaunched { updateStatusItem() }
        }
    }

    private(set) var loginStatus: SMAppService.Status = .notRegistered
    private(set) var loginError: String?
    private(set) var unavailableShortcuts: Set<DesktopAction> = []
    private var shortcuts: [DesktopAction: DesktopShortcut]
    @ObservationIgnored var shortcutInput: ((DesktopShortcut) -> Void)?

    private let defaults: UserDefaults
    private let globalShortcuts = DesktopShortcuts()
    private let loginService = SMAppService.mainApp
    private var hasLaunched = false
    private static let miniWindowSize = NSSize(width: 540, height: 380)
    private var shouldHideInitialWindow = false
    private var statusItem: NSStatusItem?
    private weak var editorWindow: NSWindow?
    @ObservationIgnored private var openEditorWindow: (() -> Void)?
    @ObservationIgnored private var openSettingsWindow: (() -> Void)?
    private var miniWindows: [UUID: NSWindow] = [:]

    override convenience init() {
        self.init(defaults: .standard)
    }

    init(defaults: UserDefaults, notesDirectory: URL? = nil) {
        self.defaults = defaults
        store = NotesStore(directory: notesDirectory, defaults: defaults)
        preferences = EditorPreferences(defaults: defaults)
        hidesDockIcon = defaults.bool(forKey: "hidesDockIcon")
        hidesMenuBarIcon = defaults.bool(forKey: "hidesMenuBarIcon")
        shortcuts = Dictionary(uniqueKeysWithValues: DesktopAction.allCases.map { action in
            let shortcut = defaults.data(forKey: "globalShortcut.\(action)")
                .flatMap { try? JSONDecoder().decode(DesktopShortcut.self, from: $0) } ?? action.defaultShortcut
            return (action, shortcut)
        })
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hasLaunched = true
        let launchEvent = NSAppleEventManager.shared().currentAppleEvent
        shouldHideInitialWindow = shouldHideInitialWindow || launchEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue ==
            OSType(keyAELaunchedAsLogInItem)
        hideInitialWindowIfNeeded()
        updateDockIcon()
        updateStatusItem()
        loginStatus = loginService.status
        globalShortcuts.onAction = { [weak self] action in self?.run(action) }
        for action in DesktopAction.allCases where !globalShortcuts.register(shortcut(for: action), for: action) {
            unavailableShortcuts.insert(action)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if !hasLaunched { shouldHideInitialWindow = true }
        for url in urls where url.isFileURL { openFile(url) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        loginStatus = loginService.status
        store.purgeExpiredTrash()
        for case let document as TextFileDocument in NSDocumentController.shared.documents { document.reloadIfChanged() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showEditor()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
        globalShortcuts.stop()
    }

    func connectEditor(_ window: NSWindow) {
        editorWindow = window
        alignWindowControls(in: window)
        hideInitialWindowIfNeeded()
    }

    /// An empty toolbar makes macOS center the window controls in the editor's header, as in other toolbar windows.
    private func alignWindowControls(in window: NSWindow) {
        guard window.toolbar == nil else { return }
        let toolbar = NSToolbar(identifier: "editor")
        toolbar.allowsUserCustomization = false
        toolbar.isVisible = !window.styleMask.contains(.fullScreen)
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        cancelTitleBarInset(in: window)
        // In full screen, the empty toolbar would cover the header.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(editorDidEnterFullScreen), name: NSWindow.didEnterFullScreenNotification, object: window)
        center.addObserver(self, selector: #selector(editorDidExitFullScreen), name: NSWindow.didExitFullScreenNotification, object: window)
    }

    /// The editor draws its own header under the title bar. SwiftUI ignores clicks in that header
    /// if the title bar's safe area is taller than the header.
    private func cancelTitleBarInset(in window: NSWindow) {
        window.contentView?.additionalSafeAreaInsets.top = window.contentLayoutRect.maxY - window.frame.height
    }

    @objc private func editorDidEnterFullScreen(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        window.toolbar?.isVisible = false
        window.contentView?.additionalSafeAreaInsets.top = 0
    }

    @objc private func editorDidExitFullScreen(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        window.toolbar?.isVisible = true
        cancelTitleBarInset(in: window)
    }

    /// Called from the menu commands, which exist even if a file launched the app without its main window.
    func connectWindowActions(openEditor: @escaping () -> Void, openSettings: @escaping () -> Void) {
        openEditorWindow = openEditor
        openSettingsWindow = openSettings
    }

    func shortcut(for action: DesktopAction) -> DesktopShortcut {
        shortcuts[action] ?? action.defaultShortcut
    }

    func setShortcut(_ shortcut: DesktopShortcut, for action: DesktopAction) -> String? {
        if let other = DesktopAction.allCases.first(where: { $0 != action && self.shortcut(for: $0).matches(shortcut) }) {
            return "This shortcut is already assigned to \(other.rawValue)."
        }
        guard globalShortcuts.register(shortcut, for: action) else {
            return "macOS couldn’t register this shortcut. Choose another combination."
        }
        shortcuts[action] = shortcut
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: "globalShortcut.\(action)")
        unavailableShortcuts.remove(action)
        return nil
    }

    var opensAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func setOpensAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try loginService.register() }
            else { try loginService.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = loginService.status
    }

    func showMiniEditor(for id: UUID) {
        guard let note = store.editableNote(id) else { return }
        if let existingWindow = miniWindows[id] {
            present(existingWindow)
            return
        }

        let window = makeMiniWindow()
        window.title = note.title
        window.titleVisibility = .hidden
        window.delegate = self
        setContent(MiniEditorView(
            noteID: id, store: store, preferences: preferences,
            openNoteLink: { [weak self] file, heading in
                guard let self, self.store.openNoteLink(file, heading: heading) else { return }
                self.showEditor()
            },
            openSearchResult: { [weak self] note, query in
                guard let self else { return }
                self.store.openSearchResult(note, query: query)
                self.showEditor()
            },
            onDeletion: { [weak window] in window?.close() },
            onTitleChange: { [weak window] title in window?.title = title }
        ), in: window)
        miniWindows[id] = window
        present(window)
    }

    /// Opens a Markdown or text file in a mini editor that saves back to the file.
    func openFile(_ url: URL) {
        if let id = store.noteID(forFileAt: url) {
            if store.editableNote(id) != nil {
                showMiniEditor(for: id)
            } else {
                store.select(id)
                showEditor()
            }
            return
        }

        let documents = NSDocumentController.shared
        documents.autosavingDelay = 1
        if let window = documents.document(for: url)?.windowControllers.first?.window {
            present(window)
            return
        }
        do {
            let document = try TextFileDocument(contentsOf: url, ofType: documents.typeForContents(of: url))
            let window = makeMiniWindow()
            setContent(TextFileEditorView(
                content: document.content, directory: url.deletingLastPathComponent(), preferences: preferences,
                openNoteLink: { [weak self, weak document] file, heading in
                    self?.openLink(to: file, heading: heading, from: document?.fileURL ?? url)
                },
                onChange: { [weak document] in document?.updateText($0) }
            ), in: window)
            documents.addDocument(document)
            document.addWindowController(NSWindowController(window: window))
            documents.noteNewRecentDocumentURL(url)
            present(window)
        } catch {
            NSApp.activate()
            documents.presentError(error)
        }
    }

    private func openLink(to file: String, heading: String?, from source: URL) {
        let sibling = source.deletingLastPathComponent().appending(path: file)
        if FileManager.default.fileExists(atPath: sibling.path) { openFile(sibling) }
        else if store.openNoteLink(file, heading: heading) { showEditor() }
    }

    private func makeMiniWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.miniWindowSize),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.contentMinSize = NSSize(width: 300, height: 200)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        return window
    }

    private func setContent(_ view: some View, in window: NSWindow) {
        let hostingController = NSHostingController(rootView: view)
        hostingController.sizingOptions = []
        window.contentViewController = hostingController
        window.setContentSize(Self.miniWindowSize)
        if let frame = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        } else {
            window.center()
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let id = miniWindows.first(where: { $0.value === window })?.key else { return }
        store.saveNow()
        miniWindows.removeValue(forKey: id)
    }

    private func run(_ action: DesktopAction) {
        if let shortcutInput {
            shortcutInput(shortcut(for: action))
            return
        }
        switch action {
        case .openEditor: showEditor()
        case .newMiniNote: newMiniNote()
        }
    }

    private func hideInitialWindowIfNeeded() {
        guard shouldHideInitialWindow, let editorWindow else { return }
        shouldHideInitialWindow = false
        DispatchQueue.main.async { [weak editorWindow] in editorWindow?.orderOut(nil) }
    }

    private func updateDockIcon() {
        let policy: NSApplication.ActivationPolicy = hidesDockIcon ? .accessory : .regular
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    private func updateStatusItem() {
        if hidesMenuBarIcon {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "FocusWrite"
        let icon = NSImage(named: "NotesMenuBar")
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.setAccessibilityLabel("FocusWrite")
        item.button?.toolTip = "FocusWrite"

        let menu = NSMenu()
        for (title, symbol, action) in [
            ("Open FocusWrite", "app-window", #selector(showEditor)),
            ("New Mini Note", "square-pen", #selector(newMiniNote)),
            ("Today’s Note", "calendar-plus", #selector(openTodaysMiniNote)),
            ("Settings…", "settings", #selector(showSettings)),
            ("Quit FocusWrite", "power", #selector(quit))
        ] {
            if action == #selector(quit) { menu.addItem(.separator()) }
            let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
            menuItem.image = Lucide.nativeImage(symbol)
            menuItem.target = self
            menu.addItem(menuItem)
        }
        item.menu = menu
        statusItem = item
    }

    @objc func showEditor() {
        shouldHideInitialWindow = false
        if let editorWindow, editorWindow.isVisible || editorWindow.isMiniaturized {
            present(editorWindow)
        } else {
            NSApp.activate()
            openEditorWindow?()
        }
    }

    @objc func newMiniNote() {
        showMiniEditor(for: store.createNote(selecting: false))
    }

    func showTodaysNote() {
        store.openDailyNote()
        showEditor()
    }

    @objc private func openTodaysMiniNote() {
        if let id = store.openDailyNote(selecting: false) { showMiniEditor(for: id) }
        else { showEditor() }
    }

    @objc private func showSettings() {
        NSApp.activate()
        openSettingsWindow?()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func present(_ window: NSWindow) {
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

struct DesktopWindowAttachment: NSViewRepresentable {
    let desktop: DesktopController

    func makeNSView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        view.onAttach = { desktop.connectEditor($0) }
        return view
    }

    func updateNSView(_ view: AttachmentView, context: Context) {}

    final class AttachmentView: NSView {
        var onAttach: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onAttach?(window) }
        }
    }
}

extension View {
    func miniEditorStyle(_ theme: EditorTheme) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.palette.paper.ignoresSafeArea())
            .foregroundStyle(theme.palette.ink)
            .tint(theme.palette.accent)
            .preferredColorScheme(theme.colorScheme)
    }
}

private struct MiniEditorView: View {
    let noteID: UUID
    let store: NotesStore
    let preferences: EditorPreferences
    let openNoteLink: (String, String?) -> Void
    let openSearchResult: (Note, String?) -> Void
    let onDeletion: () -> Void
    let onTitleChange: (String) -> Void
    @State private var showsContentsSheet = false
    @State private var librarySearch: NoteLibrarySearchMode?

    private var note: Note? { store.editableNote(noteID) }

    var body: some View {
        Group {
            if let note {
                OutlinedWritingSurface(source: note.text, imageDirectory: store.directory, preferences: preferences,
                                       usesInlineContents: false, showsContentsSheet: $showsContentsSheet,
                                       openNoteLink: openNoteLink, onShortcut: performShortcut) {
                    store.updateText($0, for: noteID)
                }
            }
        }
        .miniEditorStyle(preferences.theme)
        .sheet(item: $librarySearch) { mode in
            NoteLibrarySearchView(notes: store.activeNotes, mode: mode, palette: preferences.theme.palette) { note, query in
                DispatchQueue.main.async { openSearchResult(note, query) }
            }
        }
        .onChange(of: note?.title) { _, title in
            if let title { onTitleChange(title) }
            else { onDeletion() }
        }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        switch shortcut {
        case .searchNotes: librarySearch = .allNotes
        case .quickOpen: librarySearch = .titles
        default: return false
        }
        return true
    }
}
#endif
