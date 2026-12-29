import Foundation
import Observation

struct Note: Identifiable {
    let id: UUID
    fileprivate let fileName: String
    fileprivate(set) var text: String
    let created: Date
    fileprivate(set) var modified: Date

    var title: String {
        let metadata = MarkdownMetadata.read(from: text)
        if let title = metadata?.title { return title }
        let body = metadata.map { (text as NSString).substring(from: NSMaxRange($0.source)) } ?? text
        guard let line = body.split(whereSeparator: \.isNewline).first(where: {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }) else { return "Untitled" }

        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let hashes = trimmed.prefix(while: { $0 == "#" })
        if (1...6).contains(hashes.count), trimmed.dropFirst(hashes.count).first?.isWhitespace == true {
            let heading = trimmed.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
            return heading.isEmpty ? "Untitled" : heading
        }
        return trimmed
    }
}

enum NoteListSort: String, CaseIterable {
    case edited = "Edit Date"
    case created = "Creation Date"
    case title = "Title"

    func sorted(_ notes: [Note]) -> [Note] {
        switch self {
        case .edited, .created:
            let date = self == .edited ? \Note.modified : \Note.created
            return notes.sorted {
                $0[keyPath: date] == $1[keyPath: date] ? $0.id.uuidString < $1.id.uuidString :
                    $0[keyPath: date] > $1[keyPath: date]
            }
        case .title:
            return notes.map { (note: $0, title: $0.title) }.sorted {
                let comparison = $0.title.localizedStandardCompare($1.title)
                return comparison == .orderedSame ? $0.note.id.uuidString < $1.note.id.uuidString : comparison == .orderedAscending
            }.map(\.note)
        }
    }
}

struct NoteHeadingRequest: Equatable {
    let id = UUID()
    let noteID: UUID
    let heading: String
}

struct NoteFindRequest: Equatable {
    let id = UUID()
    let noteID: UUID
    let query: String
}

@MainActor
@Observable
final class NotesStore {
    private(set) var notes: [Note] = []
    private(set) var isSaving = false
    private(set) var loadError: String?
    private(set) var organizationLoadError: String?
    private(set) var saveError: String?
    private(set) var headingRequest: NoteHeadingRequest?
    private(set) var findRequest: NoteFindRequest?
    private(set) var scope: NoteScope = .all
    private var organization = NoteOrganization()

    private(set) var selectedID: UUID? {
        didSet { defaults.set(selectedID?.uuidString, forKey: "selectedNote") }
    }

    var selectedNote: Note? {
        notes.first { $0.id == selectedID }
    }

    var visibleNotes: [Note] {
        notes.filter { includes($0.id) }
    }

    var folders: [NoteFolder] {
        organization.folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func folderPath(for folder: NoteFolder) -> String {
        var names = [folder.name]
        var seen = Set([folder.id])
        var parent = folder.parentID
        while let id = parent, seen.insert(id).inserted, let folder = organization.folders.first(where: { $0.id == id }) {
            names.append(folder.name)
            parent = folder.parentID
        }
        return names.reversed().joined(separator: " / ")
    }

    var tagTree: [NoteTagBranch] {
        var seen = Set<NoteTag>()
        let tags = notes.flatMap { self.tags(for: $0.id) }.filter { seen.insert($0).inserted }
        return NoteTagBranch.tree(for: tags)
    }

    var scopeTitle: String {
        switch scope {
        case .all: "All Notes"
        case .unfiled: "Unfiled"
        case .folder(let id): folders.first { $0.id == id }?.name ?? "Folder"
        case .tag(let tag): tag.label
        }
    }

    let directory: URL
    private let defaults: UserDefaults
    private var pending: Set<UUID> = []
    private var organizationNeedsSave = false
    private var saveTask: Task<Void, Never>?

    private var hasCreatedWelcomeNote: Bool {
        get { defaults.bool(forKey: "hasCreatedWelcomeNote") }
        set { defaults.set(newValue, forKey: "hasCreatedWelcomeNote") }
    }

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.directory = directory ?? URL.applicationSupportDirectory
            .appending(path: "FocusWrite", directoryHint: .isDirectory)
            .appending(path: "Notes", directoryHint: .isDirectory)
        loadNotes()
        loadOrganization()
        createWelcomeNoteIfNeeded()
    }

    private func createWelcomeNoteIfNeeded() {
        guard !hasCreatedWelcomeNote else { return }
        if notes.contains(where: { $0.id == WelcomeNote.id }) {
            hasCreatedWelcomeNote = true
        } else if loadError == nil {
            createNote(id: WelcomeNote.id, text: WelcomeNote.text, selecting: false)
        }
    }

    func select(_ id: UUID) {
        guard notes.contains(where: { $0.id == id }) else { return }
        if !includes(id) { scope = .all }
        changeSelection(to: id)
    }

    func browse(_ scope: NoteScope, sort: NoteListSort? = nil) {
        self.scope = scope
        if let selectedID, includes(selectedID) { return }
        let visible = visibleNotes
        changeSelection(to: (sort?.sorted(visible) ?? visible).first?.id)
    }

    private func changeSelection(to id: UUID?) {
        guard selectedID != id else { return }
        headingRequest = nil
        findRequest = nil
        saveNow()
        selectedID = id
    }

    func openSearchResult(_ note: Note, query: String?) {
        select(note.id)
        findRequest = query.map { NoteFindRequest(noteID: note.id, query: $0) }
    }

    @discardableResult
    func openNoteLink(_ file: String, heading: String?) -> Bool {
        let title = (file as NSString).deletingPathExtension
        guard let note = notes.first(where: { $0.fileName.localizedCaseInsensitiveCompare(file) == .orderedSame }) ??
            notes.first(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) else { return false }
        select(note.id)
        headingRequest = heading.map { NoteHeadingRequest(noteID: note.id, heading: $0) }
        return true
    }

    func createNote() {
        createNote(selecting: true)
    }

    @discardableResult
    func createNote(selecting: Bool) -> UUID {
        createNote(id: UUID(), text: "", selecting: selecting)
    }

    @discardableResult
    private func createNote(id: UUID, text: String, selecting: Bool) -> UUID {
        let now = Date.now
        let note = Note(id: id, fileName: id.uuidString + ".md", text: text, created: now, modified: now)
        notes.insert(note, at: 0)
        if selecting {
            switch scope {
            case .folder(let folder):
                organization.placements[id] = folder
                organizationNeedsSave = true
            case .tag(let tag):
                organization.tags[id] = [tag]
                organizationNeedsSave = true
            case .all, .unfiled:
                break
            }
        }
        if selecting || (selectedID == nil && includes(id)) {
            selectedID = note.id
            headingRequest = nil
            findRequest = nil
        }
        pending.insert(note.id)
        saveNow()
        return id
    }

    func updateText(_ text: String, for id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
              notes[index].text != text else { return }

        notes[index].text = text
        notes[index].modified = .now
        pending.insert(id)
        isSaving = true

        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard !pending.isEmpty || organizationNeedsSave else { return }

        saveError = nil
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for note in notes where pending.contains(note.id) {
                let file = fileURL(for: note)
                try Data(note.text.utf8).write(to: file, options: .atomic)
                try FileManager.default.setAttributes(
                    [.creationDate: note.created, .modificationDate: note.modified], ofItemAtPath: file.path
                )
                pending.remove(note.id)
                if note.id == WelcomeNote.id { hasCreatedWelcomeNote = true }
            }
            if organizationNeedsSave {
                try JSONEncoder().encode(organization).write(to: organizationURL, options: .atomic)
                organizationNeedsSave = false
            }
        } catch {
            saveError = error.localizedDescription
        }
        isSaving = false
    }

    func deleteNote(_ id: UUID, sort: NoteListSort? = nil) throws {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }

        let url = fileURL(for: notes[index])
        if FileManager.default.fileExists(atPath: url.path) {
            #if os(macOS)
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            #else
            try FileManager.default.removeItem(at: url)
            #endif
        }

        if id == WelcomeNote.id { hasCreatedWelcomeNote = true }
        let visible = visibleNotes
        let visibleIndex = (sort?.sorted(visible) ?? visible).firstIndex { $0.id == id }
        pending.remove(id)
        notes.remove(at: index)
        let hadPlacement = organization.placements.removeValue(forKey: id) != nil
        let hadTags = organization.tags.removeValue(forKey: id) != nil
        organizationNeedsSave = organizationNeedsSave || hadPlacement || hadTags
        resetUnusedTagScope()
        if selectedID == id {
            let visible = visibleNotes
            let remaining = sort?.sorted(visible) ?? visible
            headingRequest = nil
            findRequest = nil
            selectedID = remaining.isEmpty ? nil : remaining[min(visibleIndex ?? 0, remaining.count - 1)].id
        }
        if organizationNeedsSave {
            saveNow()
        } else if pending.isEmpty {
            saveError = nil
            isSaving = false
        }
    }

    func folderID(for id: UUID) -> UUID? {
        organization.placements[id]
    }

    func tags(for id: UUID) -> [NoteTag] {
        organization.tags[id] ?? []
    }

    func createFolder(named name: String, in parentID: UUID? = nil) throws -> UUID {
        if let parentID, !organization.folders.contains(where: { $0.id == parentID }) {
            throw NoteOrganizationError.missingParent
        }
        let name = try validatedFolderName(name, in: parentID)
        let folder = NoteFolder(id: UUID(), name: name, parentID: parentID)
        organization.folders.append(folder)
        saveOrganization()
        return folder.id
    }

    func renameFolder(_ id: UUID, to name: String) throws {
        guard let index = organization.folders.firstIndex(where: { $0.id == id }) else { return }
        let name = try validatedFolderName(name, in: organization.folders[index].parentID, excluding: id)
        guard organization.folders[index].name != name else { return }
        organization.folders[index].name = name
        saveOrganization()
    }

    func deleteFolder(_ id: UUID) {
        guard organization.folders.contains(where: { $0.id == id }) else { return }
        var removed: Set<UUID> = [id]
        var pending = [id]
        while let parent = pending.popLast() {
            for child in organization.folders where child.parentID == parent {
                if removed.insert(child.id).inserted { pending.append(child.id) }
            }
        }
        organization.folders.removeAll { removed.contains($0.id) }
        organization.placements = organization.placements.filter { !removed.contains($0.value) }
        if case .folder(let selected) = scope, removed.contains(selected) { browse(.unfiled) }
        saveOrganization()
    }

    func moveNote(_ id: UUID, to folder: UUID?) {
        guard organizationLoadError == nil, notes.contains(where: { $0.id == id }),
              folder == nil || organization.folders.contains(where: { $0.id == folder }),
              folderID(for: id) != folder else { return }
        organization.placements[id] = folder
        if selectedID == id, !includes(id) { scope = folder.map(NoteScope.folder) ?? .unfiled }
        saveOrganization()
    }

    func setTags(_ tags: [NoteTag], for id: UUID) throws {
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }
        guard notes.contains(where: { $0.id == id }) else { return }
        var seen = Set<NoteTag>()
        let unique = tags.filter { seen.insert($0).inserted }
        guard unique.map(\.path) != self.tags(for: id).map(\.path) else { return }
        organization.tags[id] = unique.isEmpty ? nil : unique
        resetUnusedTagScope()
        if selectedID == id, !includes(id) { scope = .all }
        saveOrganization()
    }

    private func includes(_ id: UUID) -> Bool {
        switch scope {
        case .all: true
        case .unfiled: folderID(for: id) == nil
        case .folder(let folder): folderID(for: id) == folder
        case .tag(let tag): tags(for: id).contains(where: tag.includes)
        }
    }

    private func resetUnusedTagScope() {
        if case .tag = scope, !notes.contains(where: { includes($0.id) }) { scope = .all }
    }

    private func validatedFolderName(_ name: String, in parentID: UUID?, excluding id: UUID? = nil) throws -> String {
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw NoteOrganizationError.emptyFolderName }
        guard !organization.folders.contains(where: {
            $0.id != id && $0.parentID == parentID && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }) else { throw NoteOrganizationError.duplicateFolderName }
        return trimmed
    }

    private func saveOrganization() {
        organizationNeedsSave = true
        saveNow()
    }

    private var organizationURL: URL {
        directory.appending(path: ".organization.json")
    }

    private func loadOrganization() {
        guard FileManager.default.fileExists(atPath: organizationURL.path) else { return }
        do {
            organization = try JSONDecoder().decode(NoteOrganization.self, from: Data(contentsOf: organizationURL))
        } catch {
            organizationLoadError = error.localizedDescription
        }
    }

    private func loadNotes() {
        let savedSelection = defaults.string(forKey: "selectedNote").flatMap(UUID.init(uuidString:))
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
        selectedID = notes.first { $0.id == savedSelection }?.id ?? notes.first?.id
    }

    private func fileURL(for note: Note) -> URL {
        directory.appending(path: note.fileName)
    }
}
