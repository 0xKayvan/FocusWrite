import Foundation

/// Reads and writes the files of a library: a Markdown file per note, and one file for folders, tags and the rest.
struct NoteFiles {
    let directory: URL

    private var organizationURL: URL { directory.appending(path: ".organization.json") }

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory
            .appending(path: "FocusWrite", directoryHint: .isDirectory)
            .appending(path: "Notes", directoryHint: .isDirectory)
    }

    // MARK: - Notes

    /// The notes that could be read, last edited first, and what went wrong with the others.
    func loadNotes() -> (notes: [Note], error: String?) {
        var notes: [Note] = []
        var loadError: String?
        do {
            let manager = FileManager.default
            let keys: Set<URLResourceKey> = [.creationDateKey, .contentModificationDateKey, .isRegularFileKey]
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            let files = try manager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: Array(keys),
                options: .skipsHiddenFiles
            )
            var loadedIDs: Set<UUID> = []
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where file.pathExtension == "md" {
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                      !loadedIDs.contains(id) else { continue }
                do {
                    let attributes = try file.resourceValues(forKeys: keys)
                    guard attributes.isRegularFile == true else { continue }
                    let text = try String(contentsOf: file, encoding: .utf8)
                    let modified = attributes.contentModificationDate ?? attributes.creationDate ?? .distantPast
                    notes.append(Note(
                        id: id, fileName: file.lastPathComponent, text: text,
                        created: attributes.creationDate ?? modified, modified: modified
                    ))
                    loadedIDs.insert(id)
                } catch {
                    loadError = error.localizedDescription
                }
            }
        } catch {
            loadError = error.localizedDescription
        }

        notes.sort {
            $0.modified == $1.modified ? $0.id.uuidString < $1.id.uuidString : $0.modified > $1.modified
        }
        return (notes, loadError)
    }

    func createDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func write(_ note: Note) throws {
        let file = url(for: note)
        try Data(note.text.utf8).write(to: file, options: .atomic)
        try FileManager.default.setAttributes(
            [.creationDate: note.created, .modificationDate: note.modified], ofItemAtPath: file.path
        )
    }

    func remove(_ note: Note) throws {
        do {
            let url = url(for: note)
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw CocoaError(.fileWriteUnknown)
            }
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            // The file was already removed.
        }
    }

    /// The name of the library file at `url`, or `nil` if it’s somewhere else.
    func name(ofFileAt url: URL) -> String? {
        let url = url.resolvingSymlinksInPath()
        guard url.deletingLastPathComponent().path == directory.resolvingSymlinksInPath().path else { return nil }
        return url.lastPathComponent
    }

    private func url(for note: Note) -> URL {
        directory.appending(path: note.fileName)
    }

    // MARK: - Organization

    /// The saved organization, or `nil` if there is none yet.
    func loadOrganization() throws -> NoteOrganization? {
        guard FileManager.default.fileExists(atPath: organizationURL.path) else { return nil }
        return try JSONDecoder().decode(NoteOrganization.self, from: Data(contentsOf: organizationURL))
    }

    func write(_ organization: NoteOrganization) throws {
        try JSONEncoder().encode(organization).write(to: organizationURL, options: .atomic)
    }
}
