import Foundation
import Testing

@MainActor
struct NotesStoreTests {
    private let library = TestLibrary()
    private var store: NotesStore { library.store }

    private func tag(_ path: String) -> NoteTag { NoteTag(path)! }

    // MARK: - Notes

    @Test func newLibraryGetsTheWelcomeNoteOnce() throws {
        let library = TestLibrary(welcomeNote: true)
        #expect(library.store.notes.map(\.id) == [WelcomeNote.id])
        #expect(library.store.selectedID == WelcomeNote.id)
        try library.store.deleteNote(WelcomeNote.id)
        try library.store.permanentlyDeleteNotes([WelcomeNote.id])
        library.reopen()
        #expect(library.store.notes.isEmpty)
    }

    @Test func notesAndSelectionSurviveARestart() {
        let first = library.add("# First\n\nText with ünïcode 🙂")
        let second = library.add("# Second", selecting: true)
        library.add("# Third")
        #expect(store.selectedID == second)
        library.reopen()
        #expect(store.notes.count == 3)
        #expect(library.text(first) == "# First\n\nText with ünïcode 🙂")
        #expect(store.selectedID == second)
        #expect(store.saveError == nil && store.loadError == nil)
    }

    @Test func editsAreSavedAfterAPause() async throws {
        let id = library.add("# Note")
        store.updateText("# Changed", for: id)
        #expect(store.isSaving)
        let file = library.directory.appending(path: id.uuidString + ".md")
        #expect(try String(contentsOf: file, encoding: .utf8) == "# Note")
        for _ in 0..<40 where store.isSaving { try await Task.sleep(for: .milliseconds(100)) }
        #expect(!store.isSaving)
        #expect(try String(contentsOf: file, encoding: .utf8) == "# Changed")
    }

    @Test func filesThatAreNotNotesAreIgnored() throws {
        let id = library.add("# Note")
        try Data("other".utf8).write(to: library.directory.appending(path: "other.md"))
        try Data("text".utf8).write(to: library.directory.appending(path: UUID().uuidString + ".txt"))
        library.reopen()
        #expect(store.notes.map(\.id) == [id])
    }

    @Test func linksOpenNotesByTitleOrFile() {
        let first = library.add("# First note")
        let second = library.add("# Second", selecting: true)
        #expect(store.openNoteLink("first NOTE.md", heading: "Part"))
        #expect(store.selectedID == first)
        #expect(store.headingRequest?.heading == "Part")
        #expect(store.openNoteLink(second.uuidString + ".md", heading: nil))
        #expect(store.selectedID == second)
        #expect(store.headingRequest == nil)
        #expect(!store.openNoteLink("Missing.md", heading: nil))
    }

    @Test func libraryFilesAreRecognized() {
        let id = library.add("# Note")
        #expect(store.noteID(forFileAt: library.directory.appending(path: id.uuidString + ".md")) == id)
        #expect(store.noteID(forFileAt: URL(filePath: "/tmp/\(id.uuidString).md")) == nil)
    }

    @Test func searchResultsSetAFindRequest() {
        let id = library.add("# Note about boats")
        store.openSearchResult(store.notes.first { $0.id == id }!, query: "boats")
        #expect(store.selectedID == id)
        #expect(store.findRequest?.query == "boats")
        library.add("# Other", selecting: true)
        #expect(store.findRequest == nil)
    }

    @Test func sortsNotes() {
        let b = library.add("# b"), a = library.add("# A"), c = library.add("# c10"), d = library.add("# c9")
        #expect(store.visibleNotes(sortedBy: .title).map(\.id) == [a, b, d, c])
        store.updateText("# b edited", for: b)
        #expect(store.visibleNotes(sortedBy: .edited).first?.id == b)
        #expect(store.visibleNotes(sortedBy: .created).map(\.id) == [d, c, a, b])
    }

    // MARK: - Archive and Trash

    @Test func archivingMovesSelectionToTheNextVisibleNote() throws {
        library.add("# 1"); let two = library.add("# 2"), three = library.add("# 3")
        store.select(two)
        let order = store.visibleNotes(sortedBy: .title).map(\.id)
        #expect(order[2] == three)
        try store.archiveNote(two, sort: .title)
        #expect(store.status(for: two) == .archived)
        #expect(store.selectedID == three)
        #expect(!store.activeNotes.contains { $0.id == two })
        store.browse(.archive)
        #expect(store.selectedID == two)
        try store.restoreNote(two)
        #expect(store.status(for: two) == .active)
    }

    @Test func trashedNotesGoBackWhereTheyWere() throws {
        let id = library.add("# Note")
        try store.archiveNote(id)
        try store.deleteNote(id)
        #expect(store.status(for: id).deletedAt != nil)
        #expect(store.editableNote(id) == nil)
        store.updateText("# No", for: id)
        #expect(library.text(id) == "# Note")
        library.reopen()
        try store.restoreNote(id)
        #expect(store.status(for: id) == .archived)
    }

    @Test func trashIsRemovedAfterThirtyDays() throws {
        let id = library.add("# Old"), kept = library.add("# Kept")
        try store.deleteNote(id)
        let expiration = try #require(store.trashExpirationDate(for: id))
        store.purgeExpiredTrash(now: expiration.addingTimeInterval(-60))
        #expect(store.notes.count == 2)
        store.purgeExpiredTrash(now: expiration.addingTimeInterval(1))
        #expect(store.notes.map(\.id) == [kept])
        #expect(!library.fileExists(id))
        #expect(library.fileExists(kept))
    }

    @Test func onlyTrashedNotesAreDeletedPermanently() throws {
        let active = library.add("# Active"), trashed = library.add("# Trashed")
        try store.setTags([tag("work")], for: trashed)
        try store.deleteNote(trashed)
        try store.permanentlyDeleteNotes([active, trashed])
        #expect(store.notes.map(\.id) == [active])
        #expect(library.fileExists(active) && !library.fileExists(trashed))
        #expect(store.tags(for: trashed).isEmpty)
    }

    // MARK: - Folders

    @Test func foldersNestAndKeepTheirNotes() throws {
        let work = try store.createFolder(named: " Work "), drafts = try store.createFolder(named: "Drafts", in: work)
        let id = library.add("# Note")
        #expect(store.moveNote(id, to: drafts))
        #expect(!store.moveNote(id, to: drafts))
        #expect(store.folderPath(forNote: id) == "Work / Drafts")
        try store.renameFolder(work, to: "Projects")
        store.setIconColor(.green, forFolder: work)
        library.reopen()
        #expect(store.folderPath(forNote: id) == "Projects / Drafts")
        #expect(store.folders.first { $0.id == work }?.iconColor == .green)
        store.browse(.folder(drafts))
        #expect(store.visibleNotes.map(\.id) == [id])
        store.deleteFolder(work)
        #expect(store.folders.isEmpty)
        #expect(store.folderID(for: id) == nil)
        #expect(store.scope == .unfiled)
    }

    @Test func folderNamesAreChecked() throws {
        let work = try store.createFolder(named: "Work")
        #expect(throws: NoteOrganizationError.emptyFolderName) { _ = try store.createFolder(named: "  ") }
        #expect(throws: NoteOrganizationError.duplicateFolderName) { _ = try store.createFolder(named: "Work") }
        #expect(throws: NoteOrganizationError.missingParent) { _ = try store.createFolder(named: "A", in: UUID()) }
        _ = try store.createFolder(named: "Work", in: work)
        try store.renameFolder(work, to: "Work")
    }

    @Test func newNotesJoinTheOpenFolderOrTag() throws {
        let folder = try store.createFolder(named: "Work")
        store.browse(.folder(folder))
        store.createNote()
        #expect(store.folderID(for: store.selectedID!) == folder)
        try store.setTags([tag("ideas")], for: store.selectedID!)
        store.browse(.tag(tag("ideas")))
        store.createNote()
        #expect(store.tags(for: store.selectedID!) == [tag("ideas")])
        store.browse(.trash)
        store.createNote()
        #expect(store.scope == .all)
    }

    // MARK: - Tags

    @Test func tagsAreUniqueAndColored() throws {
        let id = library.add("# Note")
        try store.setTags([tag("work/a"), tag("Work/A"), tag("ideas")], for: id)
        #expect(store.tags(for: id).map(\.path) == ["work/a", "ideas"])
        #expect(Set([tag("work"), tag("work/a"), tag("ideas")].compactMap { store.iconColor(for: $0) }).count == 3)
        store.setIconColor(.pink, for: tag("ideas"))
        store.setTagIcon("star", for: tag("ideas"))
        store.setTagIcon("not-an-icon", for: tag("work"))
        library.reopen()
        #expect(store.iconColor(for: tag("IDEAS")) == .pink)
        #expect(store.customTagIcon(for: tag("ideas")) == "star")
        #expect(store.customTagIcon(for: tag("work")) == nil)
        #expect(store.tagTree.map(\.tag.path) == ["ideas", "work"])
    }

    @Test func removingTheLastUseOfAnOpenTagShowsAllNotes() throws {
        let id = library.add("# Note")
        try store.setTags([tag("ideas")], for: id)
        store.select(id)
        store.browse(.tag(tag("ideas")))
        try store.setTags([], for: id)
        #expect(store.scope == .all)
        #expect(store.selectedID == id)
        #expect(store.tagTree.isEmpty)
    }

    // MARK: - Daily notes

    @Test func dailyNotesAreCreatedOncePerDay() throws {
        let day = DailyNoteDay()
        let id = try #require(store.openDailyNote())
        #expect(store.openDailyNote() == id)
        #expect(store.scope == .daily)
        #expect(store.dailyNoteDay(for: id) == day)
        #expect(store.selectedNote?.title == day.title(in: .system))
        let earlier = try #require(store.openDailyNote(for: day.adding(days: -3), selecting: false))
        #expect(store.visibleNotes(sortedBy: .title).map(\.id) == [id, earlier])
        library.reopen()
        #expect(store.dailyNoteID(for: day) == id)
    }

    @Test func changingTheDayRenamesTheNote() throws {
        let day = DailyNoteDay()
        let id = try #require(store.openDailyNote()), other = try #require(store.openDailyNote(for: day.adding(days: -1)))
        #expect(throws: NoteOrganizationError.dayTaken) { try store.changeDailyNoteDay(of: id, to: day.adding(days: -1)) }
        try store.changeDailyNoteDay(of: id, to: day.adding(days: -5))
        #expect(library.text(id)?.hasPrefix("# " + day.adding(days: -5).title(in: .system)) == true)
        #expect(store.dailyNoteDays(excluding: other) == [day.adding(days: -5)])
    }

    @Test func aRestoredDailyNoteGivesUpATakenDay() throws {
        let first = try #require(store.openDailyNote())
        try store.deleteNote(first)
        let second = try #require(store.openDailyNote())
        #expect(first != second)
        try store.restoreNote(first)
        #expect(store.dailyNoteDay(for: first) == nil)
        #expect(store.dailyNoteDay(for: second) == DailyNoteDay())
    }

    // MARK: - Damaged data

    @Test func damagedOrganizationIsNotOverwritten() throws {
        let id = library.add("# Note")
        let file = library.directory.appending(path: ".organization.json")
        try Data("{ damaged".utf8).write(to: file)
        library.reopen()
        #expect(store.organizationLoadError != nil)
        #expect(store.notes.map(\.id) == [id])
        #expect(throws: NoteOrganizationError.unavailable) { try store.setTags([tag("a")], for: id) }
        #expect(throws: NoteOrganizationError.unavailable) { try store.archiveNote(id) }
        #expect(store.openDailyNote() == nil)
        #expect(try String(contentsOf: file, encoding: .utf8) == "{ damaged")
    }

    /// The saved format of 1.2.0. Changing it would lose the folders and tags of existing libraries.
    @Test func readsTheSavedFormat() throws {
        let active = library.add("# A"), archived = library.add("# B"), trashed = library.add("# C"), folder = UUID()
        let json = """
        {"folders":[{"id":"\(folder)","name":"Work","color":"teal"}],"placements":["\(active)","\(folder)"],
        "tags":["\(active)",["work/a"]],"tagIcons":{"work":"star"},"tagColors":{"work":"red"},
        "dailyNotes":["\(active)","2026-12-31"],
        "statuses":["\(archived)",{"archived":{}},"\(trashed)",{"trashed":{"deletedAt":\(Date.now.timeIntervalSinceReferenceDate),"wasArchived":true}}]}
        """
        try Data(json.utf8).write(to: library.directory.appending(path: ".organization.json"))
        library.reopen()
        #expect(store.organizationLoadError == nil)
        #expect(store.folderPath(forNote: active) == "Work")
        #expect(store.folders.first?.iconColor == .teal)
        #expect(store.tags(for: active).map(\.path) == ["work/a"])
        #expect(store.iconColor(for: tag("work")) == .red)
        #expect(store.customTagIcon(for: tag("work")) == "star")
        #expect(store.dailyNoteDay(for: active)?.key == "2026-12-31")
        #expect(store.status(for: archived) == .archived)
        #expect(store.status(for: trashed).deletedAt != nil)
    }
}
