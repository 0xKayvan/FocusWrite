import Foundation

/// Settings that stay in memory, so tests leave no files behind.
final class TestDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func double(forKey key: String) -> Double { values[key] as? Double ?? 0 }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func set(_ value: Double, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
}

/// A notes store in its own temporary folder, with its own settings.
@MainActor
final class TestLibrary {
    let directory: URL
    let defaults = TestDefaults()
    private(set) var store: NotesStore

    init(welcomeNote: Bool = false) {
        directory = URL.temporaryDirectory.appending(path: "FocusWriteTests-" + UUID().uuidString, directoryHint: .isDirectory)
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
