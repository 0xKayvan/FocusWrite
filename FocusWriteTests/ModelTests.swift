import Foundation
import Testing

struct NoteTagTests {
    @Test func parsesPaths() {
        #expect(NoteTag(" #work / projects ")?.path == "work/projects")
        #expect(NoteTag("#a/b/c")?.lineage.map(\.path) == ["a", "a/b", "a/b/c"])
        for invalid in ["", "#", "//", "a//b", "a/", "a#b"] { #expect(NoteTag(invalid) == nil, "\(invalid)") }
        #expect(NoteTag("Work") == NoteTag("work"))
    }

    @Test func includesOnlyNestedTags() {
        let work = NoteTag("work")!
        #expect(work.includes(NoteTag("Work/a")!) && work.includes(work))
        #expect(!work.includes(NoteTag("workshop")!))
    }

    @Test func suggestsBestMatchesFirst() {
        let tags = ["homework", "a/work", "work"].map { NoteTag($0)! }
        #expect(NoteTag.suggestions(for: "#WO", in: tags).map(\.path) == ["work", "a/work", "homework"])
        #expect(NoteTag.suggestions(for: " ", in: tags).isEmpty)
    }

    @Test func buildsATree() {
        let tree = NoteTagBranch.tree(for: ["b/2", "a", "B/1"].map { NoteTag($0)! })
        #expect(tree.map { $0.tag.id } == ["a", "b"])
        #expect(tree.last?.children.map(\.tag.name) == ["1", "2"])
    }
}

struct DailyNoteDayTests {
    @Test func usesTheLocalDay() throws {
        let date = try Date("2026-12-31T23:30:00Z", strategy: .iso8601)
        #expect(DailyNoteDay(date, timeZone: TimeZone(identifier: "UTC")!).key == "2026-12-31")
        #expect(DailyNoteDay(date, timeZone: TimeZone(identifier: "Europe/Berlin")!).key == "2027-01-01")
    }

    @Test func retitlesOnlyAutomaticTitles() {
        let day = DailyNoteDay(), next = day.adding(days: 1)
        let automatic = "# \(day.title(in: .yearMonthDay))\n\nText"
        #expect(day.retitling(automatic, to: next, in: .yearMonthDay) == "# \(next.key)\n\nText")
        #expect(day.retitling("# My day\n\nText", to: next, in: .yearMonthDay) == "# My day\n\nText")
    }

    @Test func monthsHaveSixWeeks() throws {
        let day = try JSONDecoder().decode([DailyNoteDay].self, from: Data(#"["2028-02-10"]"#.utf8))[0]
        let cells = DailyNoteMonth(containing: day).cells(firstWeekday: 2)
        #expect(cells.count == 42)
        #expect(cells.compactMap(\.self).count == 29)
        // 1 February 2028 is a Tuesday.
        #expect(cells.firstIndex { $0 != nil } == 1)
    }
}

@MainActor
struct NoteTests {
    private func title(_ text: String) -> String {
        let library = TestLibrary()
        let id = library.add(text)
        return library.store.notes.first { $0.id == id }!.title
    }

    @Test func titlesComeFromTheFirstLineOrMetadata() {
        #expect(title("\n\n## Heading\nText") == "Heading")
        #expect(title("#hashtag first") == "#hashtag first")
        #expect(title("# \n\n") == "Untitled")
        #expect(title("---\ntitle: From metadata\n---\n# Heading") == "From metadata")
    }

    @Test func searchFindsTitlesAndText() {
        let library = TestLibrary()
        library.add("# Boats\n\nAbout sails"); library.add("# Trains\n\nNot boats")
        let notes = library.store.notes
        #expect(NoteLibrarySearchMode.titles.results(in: notes, matching: "boats").map(\.title) == ["Boats"])
        let results = NoteLibrarySearchMode.allNotes.results(in: notes, matching: "boats")
        #expect(results.count == 2)
        #expect(results.first { $0.title == "Trains" }?.excerpt == "Not boats")
        #expect(NoteLibrarySearchMode.allNotes.results(in: notes, matching: "").count == 2)
    }
}

@MainActor
struct EditorPreferencesTests {
    private let settings = TestDefaults()
    private var defaults: UserDefaults { settings.defaults }

    @Test func hidingTheSidebarsHidesTheContents() {
        let preferences = EditorPreferences(defaults: defaults)
        #expect(preferences.showsSidebar && preferences.showsContents && !preferences.hidesContents)
        preferences.showsSidebar = false
        #expect(preferences.hidesContents && preferences.showsContents)
        #expect(EditorPreferences(defaults: defaults).hidesContents)
        preferences.showsSidebar = true
        #expect(!preferences.hidesContents)
    }

    @Test func settingsAreRestored() {
        let preferences = EditorPreferences(defaults: defaults)
        preferences.width = .wide
        preferences.theme = .lamplight
        preferences.noteListSort = .title
        preferences.setFamily("Georgia", for: .heading)
        preferences.setSize(3, for: .body)
        let restored = EditorPreferences(defaults: defaults)
        #expect(restored.width == .wide && restored.theme == .lamplight && restored.noteListSort == .title)
        #expect(restored.family(for: .heading) == "Georgia")
        #expect(restored.size(for: .body) == 11)
    }
}
