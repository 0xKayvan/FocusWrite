import Foundation
import Observation

struct Note: Identifiable {
    static let initialText = "# "

    /// New notes hold only a heading, so writing starts after it.
    static func startsAtEnd(_ text: String) -> Bool {
        text == initialText || (text.hasPrefix("# ") && text.hasSuffix("\n\n") && !text.dropLast(2).contains(where: \.isNewline))
    }

    let id: UUID
    fileprivate let fileName: String
    fileprivate(set) var text: String
    let created: Date
    fileprivate(set) var modified: Date

    var title: String {
        let metadata = MarkdownMetadata.read(from: text)
        if let title = metadata?.title { return title }
        let body = metadata.map { (text as NSString).substring(from: NSMaxRange($0.source)) } ?? text
        for line in body.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let hashes = trimmed.prefix(while: { $0 == "#" })
            let content = trimmed.dropFirst(hashes.count)
            let isHeading = (1...6).contains(hashes.count) && (content.isEmpty || content.first?.isWhitespace == true)
            let title = isHeading ? content.trimmingCharacters(in: .whitespaces) : trimmed
            if !title.isEmpty { return title }
        }
        return "Untitled"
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
    private static let trashRetention: TimeInterval = 30 * 24 * 60 * 60

    private(set) var notes: [Note] = []
    private(set) var isSaving = false
    private(set) var loadError: String?
    private(set) var organizationLoadError: String?
    private(set) var saveError: String?
    private(set) var trashCleanupError: String?
    private(set) var headingRequest: NoteHeadingRequest?
    private(set) var findRequest: NoteFindRequest?
    private(set) var tagSelectionRequest = UUID()
    private(set) var scope: NoteScope = .all
    private var organization = NoteOrganization()
    /// Where the insertion point was in the notes opened since launch.
    @ObservationIgnored var selections: [UUID: NSRange] = [:]

    private(set) var selectedID: UUID? {
        didSet { defaults.set(selectedID?.uuidString, forKey: "selectedNote") }
    }

    var selectedNote: Note? {
        notes.first { $0.id == selectedID }
    }

    var visibleNotes: [Note] {
        notes.filter { includes($0.id) }
    }

    func visibleNotes(sortedBy sort: NoteListSort?) -> [Note] {
        let visible = visibleNotes
        guard scope == .daily, let days = organization.dailyNotes else { return sort?.sorted(visible) ?? visible }
        return visible.sorted { left, right in
            guard let leftDay = days[left.id], let rightDay = days[right.id], leftDay != rightDay else {
                return left.id.uuidString < right.id.uuidString
            }
            return leftDay > rightDay
        }
    }

    var activeNotes: [Note] {
        notes.filter { status(for: $0.id) == .active }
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
        let tags = activeNotes.flatMap { self.tags(for: $0.id) }.filter { seen.insert($0).inserted }
        return NoteTagBranch.tree(for: tags)
    }

    var scopeTitle: String {
        switch scope {
        case .all: "All Notes"
        case .daily: "Daily Notes"
        case .unfiled: "Unfiled"
        case .folder(let id): folders.first { $0.id == id }?.name ?? "Folder"
        case .tag(let tag): tag.label
        case .archive: "Archive"
        case .trash: "Trash"
        }
    }

    let directory: URL
    private let defaults: UserDefaults
    private var pending: Set<UUID> = []
    private var organizationNeedsSave = false
    private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var trashCleanupTask: Task<Void, Never>?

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
        purgeExpiredTrash()
        let savedSelection = defaults.string(forKey: "selectedNote").flatMap(UUID.init(uuidString:))
        let active = activeNotes
        selectedID = active.first { $0.id == savedSelection }?.id ?? active.first?.id
        createWelcomeNoteIfNeeded()
    }

    deinit { trashCleanupTask?.cancel() }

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
        if !includes(id) {
            switch status(for: id) {
            case .active: scope = .all
            case .archived: scope = .archive
            case .trashed: scope = .trash
            }
        }
        changeSelection(to: id)
    }

    func browse(_ scope: NoteScope, sort: NoteListSort? = nil) {
        self.scope = scope
        if case .tag = scope { tagSelectionRequest = UUID() }
        if let selectedID, includes(selectedID) { return }
        changeSelection(to: visibleNotes(sortedBy: sort).first?.id)
    }

    private func changeSelection(to id: UUID?) {
        guard selectedID != id else { return }
        headingRequest = nil
        findRequest = nil
        saveNow()
        selectedID = id
    }

    func openSearchResult(_ note: Note, query: String?) {
        guard activeNotes.contains(where: { $0.id == note.id }) else { return }
        select(note.id)
        findRequest = query.map { NoteFindRequest(noteID: note.id, query: $0) }
    }

    @discardableResult
    func openNoteLink(_ file: String, heading: String?) -> Bool {
        let title = (file as NSString).deletingPathExtension
        let available = notes.filter { status(for: $0.id).deletedAt == nil }
        guard let note = available.first(where: { $0.fileName.localizedCaseInsensitiveCompare(file) == .orderedSame }) ??
            available.first(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) else { return false }
        select(note.id)
        headingRequest = heading.map { NoteHeadingRequest(noteID: note.id, heading: $0) }
        return true
    }

    /// The library note stored at `url`, if there is one.
    func noteID(forFileAt url: URL) -> UUID? {
        let url = url.resolvingSymlinksInPath()
        guard url.deletingLastPathComponent().path == directory.resolvingSymlinksInPath().path else { return nil }
        return notes.first { $0.fileName.caseInsensitiveCompare(url.lastPathComponent) == .orderedSame }?.id
    }

    func createNote() {
        createNote(selecting: true)
    }

    @discardableResult
    func createNote(selecting: Bool) -> UUID {
        createNote(id: UUID(), text: Note.initialText, selecting: selecting)
    }

    var dailyNoteDateFormat: DailyNoteDateFormat { .saved(in: defaults) }

    func dailyNoteDay(for id: UUID) -> DailyNoteDay? {
        organization.dailyNotes?[id]
    }

    /// Days taken by active or archived notes other than `id`.
    func dailyNoteDays(excluding id: UUID) -> Set<DailyNoteDay> {
        Set(notes.lazy.filter { $0.id != id && self.status(for: $0.id).deletedAt == nil }.compactMap { self.dailyNoteDay(for: $0.id) })
    }

    func dailyNoteID(for day: DailyNoteDay) -> UUID? {
        let ids = notes.lazy.map(\.id).filter { self.dailyNoteDay(for: $0) == day }
        return ids.first { self.status(for: $0) == .active } ?? ids.first { self.status(for: $0) == .archived }
    }

    func changeDailyNoteDay(of id: UUID, to day: DailyNoteDay) throws {
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }
        guard status(for: id) == .active, let note = notes.first(where: { $0.id == id }),
              let previous = dailyNoteDay(for: id), previous != day else { return }
        guard dailyNoteID(for: day) == nil else { throw NoteOrganizationError.dayTaken }
        organization.dailyNotes?[id] = day
        updateText(previous.retitling(note.text, to: day, in: dailyNoteDateFormat), for: id)
        saveOrganization()
    }

    /// Opens the note for `day`, creating it first if needed.
    @discardableResult
    func openDailyNote(for day: DailyNoteDay = DailyNoteDay(), selecting: Bool = true) -> UUID? {
        if let id = dailyNoteID(for: day) {
            if selecting {
                if status(for: id) == .active { scope = .daily }
                select(id)
            }
            return id
        }
        guard organizationLoadError == nil else { return nil }
        return createNote(id: UUID(), text: day.noteText(in: dailyNoteDateFormat), day: day, selecting: selecting)
    }

    @discardableResult
    private func createNote(id: UUID, text: String, day: DailyNoteDay? = nil, selecting: Bool) -> UUID {
        let now = Date.now
        let note = Note(id: id, fileName: id.uuidString + ".md", text: text, created: now, modified: now)
        notes.insert(note, at: 0)
        if let day {
            organization.dailyNotes = (organization.dailyNotes ?? [:]).merging([id: day]) { $1 }
            organizationNeedsSave = true
            if selecting { scope = .daily }
        } else if selecting {
            switch scope {
            case .folder(let folder):
                organization.placements[id] = folder
                organizationNeedsSave = true
            case .tag(let tag):
                organization.tags[id] = [tag]
                organizationNeedsSave = true
            case .daily, .archive, .trash:
                scope = .all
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
        guard status(for: id).deletedAt == nil,
              let index = notes.firstIndex(where: { $0.id == id }),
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
                try writeOrganization(organization)
                organizationNeedsSave = false
            }
        } catch {
            saveError = error.localizedDescription
        }
        isSaving = false
    }

    func status(for id: UUID) -> NoteStatus {
        organization.statuses?[id] ?? .active
    }

    func editableNote(_ id: UUID) -> Note? {
        guard status(for: id).deletedAt == nil else { return nil }
        return notes.first { $0.id == id }
    }

    func trashExpirationDate(for id: UUID) -> Date? {
        status(for: id).deletedAt?.addingTimeInterval(Self.trashRetention)
    }

    func archiveNote(_ id: UUID, sort: NoteListSort? = nil) throws {
        guard status(for: id) == .active else { return }
        try changeStatus(of: id, to: .archived, sort: sort)
    }

    func deleteNote(_ id: UUID, sort: NoteListSort? = nil) throws {
        let previous = status(for: id)
        guard previous.deletedAt == nil else { return }
        try changeStatus(of: id, to: .trashed(deletedAt: .now, wasArchived: previous == .archived), sort: sort)
    }

    func restoreNote(_ id: UUID, sort: NoteListSort? = nil) throws {
        switch status(for: id) {
        case .active:
            return
        case .archived:
            try changeStatus(of: id, to: .active, sort: sort)
        case .trashed(let deletedAt, let wasArchived):
            guard deletedAt.addingTimeInterval(Self.trashRetention) > .now else {
                purgeExpiredTrash()
                throw NoteOrganizationError.trashExpired
            }
            try changeStatus(of: id, to: wasArchived ? .archived : .active, sort: sort)
        }
    }

    private func changeStatus(of id: UUID, to status: NoteStatus, sort: NoteListSort?) throws {
        guard notes.contains(where: { $0.id == id }) else { return }
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }

        saveNow()
        guard !pending.contains(id) else { throw NoteOrganizationError.noteNotSaved }
        let visibleIndex = visibleNotes(sortedBy: sort).firstIndex { $0.id == id }
        var updated = organization
        if self.status(for: id).deletedAt != nil, let day = dailyNoteDay(for: id), dailyNoteID(for: day) != nil {
            // Another note took this day while this one was in Trash.
            updated.dailyNotes?.removeValue(forKey: id)
        }
        updated.setStatus(status, for: id)
        try writeOrganization(updated)
        organization = updated
        organizationNeedsSave = false
        repairSelection(at: visibleIndex, sort: sort)
        purgeExpiredTrash()
    }

    func purgeExpiredTrash(now: Date = .now) {
        guard organizationLoadError == nil else { return }
        let cutoff = now.addingTimeInterval(-Self.trashRetention)
        let expired = (organization.statuses ?? [:]).compactMap { id, status in
            status.deletedAt.flatMap { $0 <= cutoff ? id : nil }
        }
        do {
            try removeTrashedNotes(expired)
            trashCleanupError = nil
        } catch {
            trashCleanupError = error.localizedDescription
        }
        scheduleTrashCleanup(after: now)
    }

    func permanentlyDeleteNotes(_ ids: [UUID], sort: NoteListSort? = nil) throws {
        defer { purgeExpiredTrash() }
        try removeTrashedNotes(ids, sort: sort)
    }

    private func removeTrashedNotes(_ ids: [UUID], sort: NoteListSort? = nil) throws {
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }
        let trashed = ids.filter { status(for: $0).deletedAt != nil }
        guard !trashed.isEmpty else { return }

        let visibleIndex = visibleNotes(sortedBy: sort).firstIndex { $0.id == selectedID }
        var removed: Set<UUID> = []
        var firstError: Error?
        for id in trashed {
            if let note = notes.first(where: { $0.id == id }) {
                do {
                    let url = fileURL(for: note)
                    guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    try FileManager.default.removeItem(at: url)
                } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
                    // The file was already removed.
                } catch {
                    firstError = firstError ?? error
                    continue
                }
            } else if loadError != nil {
                continue
            }
            organization.setStatus(.active, for: id)
            organization.placements.removeValue(forKey: id)
            organization.tags.removeValue(forKey: id)
            organization.dailyNotes?.removeValue(forKey: id)
            removed.insert(id)
        }
        if !removed.isEmpty {
            notes.removeAll { removed.contains($0.id) }
            pending.subtract(removed)
            repairSelection(at: visibleIndex, sort: sort)
            saveOrganization()
        }
        if let firstError { throw firstError }
    }

    private func scheduleTrashCleanup(after purgeDate: Date) {
        trashCleanupTask?.cancel()
        trashCleanupTask = nil
        let expirations = (organization.statuses ?? [:]).values.compactMap {
            $0.deletedAt?.addingTimeInterval(Self.trashRetention)
        }
        guard let next = expirations.filter({ $0 > purgeDate }).min() else { return }
        trashCleanupTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow))) }
            catch { return }
            self?.purgeExpiredTrash()
        }
    }

    private func repairSelection(at index: Int? = nil, sort: NoteListSort? = nil) {
        resetUnusedTagScope()
        let remaining = visibleNotes(sortedBy: sort)
        guard let selectedID, !remaining.contains(where: { $0.id == selectedID }) else { return }
        headingRequest = nil
        findRequest = nil
        self.selectedID = remaining.isEmpty ? nil : remaining[min(index ?? 0, remaining.count - 1)].id
    }

    func folderID(for id: UUID) -> UUID? {
        organization.placements[id]
    }

    func folderPath(forNote noteID: UUID) -> String? {
        guard let id = folderID(for: noteID),
              let folder = organization.folders.first(where: { $0.id == id }) else { return nil }
        return folderPath(for: folder)
    }

    func tags(for id: UUID) -> [NoteTag] {
        organization.tags[id] ?? []
    }

    func tagIcon(for tag: NoteTag) -> String {
        customTagIcon(for: tag) ?? TagIconSuggestions.icon(for: tag)
    }

    func customTagIcon(for tag: NoteTag) -> String? {
        guard let icon = organization.tagIcons?[tag.id], Lucide.hasIcon(icon) else { return nil }
        return icon
    }

    func setTagIcon(_ icon: String?, for tag: NoteTag) {
        guard organizationLoadError == nil, organization.tagIcons?[tag.id] != icon else { return }
        if let icon, !Lucide.hasIcon(icon) { return }
        var icons = organization.tagIcons ?? [:]
        icons[tag.id] = icon
        organization.tagIcons = icons.isEmpty ? nil : icons
        saveOrganization()
    }

    func iconColor(for tag: NoteTag) -> SidebarIconColor? {
        organization.tagColors?[tag.id].flatMap(SidebarIconColor.init(rawValue:))
    }

    func setIconColor(_ color: SidebarIconColor?, for tag: NoteTag) {
        guard organizationLoadError == nil, organization.tagColors?[tag.id] != color?.rawValue else { return }
        var colors = organization.tagColors ?? [:]
        colors[tag.id] = color?.rawValue
        organization.tagColors = colors.isEmpty ? nil : colors
        saveOrganization()
    }

    func setIconColor(_ color: SidebarIconColor?, forFolder id: UUID) {
        guard organizationLoadError == nil, let index = organization.folders.firstIndex(where: { $0.id == id }),
              organization.folders[index].color != color?.rawValue else { return }
        organization.folders[index].color = color?.rawValue
        saveOrganization()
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

    @discardableResult
    func moveNote(_ id: UUID, to folder: UUID?) -> Bool {
        guard organizationLoadError == nil, notes.contains(where: { $0.id == id }),
              status(for: id) == .active,
              folder == nil || organization.folders.contains(where: { $0.id == folder }),
              folderID(for: id) != folder else { return false }
        organization.placements[id] = folder
        if selectedID == id, !includes(id) {
            scope = folder.map(NoteScope.folder) ?? (dailyNoteDay(for: id) == nil ? .unfiled : .daily)
        }
        saveOrganization()
        return true
    }

    func setTags(_ tags: [NoteTag], for id: UUID) throws {
        guard organizationLoadError == nil else { throw NoteOrganizationError.unavailable }
        guard status(for: id) == .active, notes.contains(where: { $0.id == id }) else { return }
        var seen = Set<NoteTag>()
        let unique = tags.filter { seen.insert($0).inserted }
        guard unique.map(\.path) != self.tags(for: id).map(\.path) else { return }
        organization.assignColors(toNewTagsIn: unique)
        organization.tags[id] = unique.isEmpty ? nil : unique
        resetUnusedTagScope()
        if selectedID == id, !includes(id) { scope = .all }
        saveOrganization()
    }

    private func includes(_ id: UUID) -> Bool {
        switch (scope, status(for: id)) {
        case (.all, .active), (.archive, .archived), (.trash, .trashed): true
        case (.daily, .active): dailyNoteDay(for: id) != nil
        case (.unfiled, .active): folderID(for: id) == nil && dailyNoteDay(for: id) == nil
        case (.folder(let folder), .active): folderID(for: id) == folder
        case (.tag(let tag), .active): tags(for: id).contains(where: tag.includes)
        default: false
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

    private func writeOrganization(_ organization: NoteOrganization) throws {
        try JSONEncoder().encode(organization).write(to: organizationURL, options: .atomic)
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
    }

    private func fileURL(for note: Note) -> URL {
        directory.appending(path: note.fileName)
    }
}
