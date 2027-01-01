import Foundation

/// Settings that are removed with this object.
final class TestDefaults {
    let name = "FocusWriteTests-" + UUID().uuidString
    var defaults: UserDefaults { UserDefaults(suiteName: name)! }

    deinit {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(name).plist"))
    }
}

/// A notes store in its own temporary folder, with its own settings.
@MainActor
final class TestLibrary {
    let directory: URL
    let defaults: UserDefaults
    private let settings = TestDefaults()
    private(set) var store: NotesStore

    init(welcomeNote: Bool = false) {
        defaults = settings.defaults
        directory = URL.temporaryDirectory.appending(path: settings.name, directoryHint: .isDirectory)
        if !welcomeNote { defaults.set(true, forKey: "hasCreatedWelcomeNote") }
        store = NotesStore(directory: directory, defaults: defaults)
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    @discardableResult
    func add(_ text: String, selecting: Bool = false) -> UUID {
        let id = store.createNote(selecting: selecting)
        store.updateText(text, for: id)
        store.saveNow()
        return id
    }

    /// Opens the same library again, as after a restart.
    func reopen() {
        store.saveNow()
        store = NotesStore(directory: directory, defaults: defaults)
    }

    func fileExists(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: directory.appending(path: id.uuidString + ".md").path)
    }

    func text(_ id: UUID) -> String? { store.notes.first { $0.id == id }?.text }
}
