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
    private var shouldHideInitialWindow = false
    private var statusItem: NSStatusItem?
    private weak var editorWindow: NSWindow?
    private var openEditorWindow: (() -> Void)?
    private var openSettingsWindow: (() -> Void)?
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
        shouldHideInitialWindow = launchEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue ==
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

    func applicationDidBecomeActive(_ notification: Notification) {
        loginStatus = loginService.status
        store.purgeExpiredTrash()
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

    func connectEditor(_ window: NSWindow, openEditor: @escaping () -> Void, openSettings: @escaping () -> Void) {
        editorWindow = window
        openEditorWindow = openEditor
        openSettingsWindow = openSettings
        hideInitialWindowIfNeeded()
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

        let size = NSSize(width: 540, height: 380)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = note.title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.contentMinSize = NSSize(width: 300, height: 200)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        let hostingController = NSHostingController(rootView: MiniEditorView(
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
        ))
        hostingController.sizingOptions = []
        window.contentViewController = hostingController
        window.setContentSize(size)
        if let frame = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        } else {
            window.center()
        }
        miniWindows[id] = window
        present(window)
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
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    func makeNSView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        let openWindow = openWindow
        let openSettings = openSettings
        view.onAttach = { window in
            desktop.connectEditor(window, openEditor: { openWindow(id: "editor") }, openSettings: { openSettings() })
        }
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(preferences.theme.palette.paper.ignoresSafeArea())
        .foregroundStyle(preferences.theme.palette.ink)
        .tint(preferences.theme.palette.accent)
        .preferredColorScheme(preferences.theme.colorScheme)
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
