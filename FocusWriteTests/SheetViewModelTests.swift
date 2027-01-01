import Foundation
import Testing

@MainActor
struct NoteTagEditorViewModelTests {
    private let library = TestLibrary()

    private func model(tags: [String], known: [String] = []) throws -> NoteTagEditorViewModel {
        let id = library.add("# Note"), other = library.add("# Other")
        try library.store.setTags(tags.map { NoteTag($0)! }, for: id)
        try library.store.setTags(known.map { NoteTag($0)! }, for: other)
        let model = NoteTagEditorViewModel(store: library.store, note: library.store.notes.first { $0.id == id }!)
        model.loadSuggestions()
        return model
    }

    @Test func savesEveryChange() throws {
        let model = try model(tags: ["work"])
        model.input = " #ideas "
        model.submit()
        #expect(library.store.tags(for: model.note.id).map(\.path) == ["work", "ideas"])
        #expect(model.input.isEmpty && !model.canAdd)
        model.input = "WORK"
        model.submit()
        #expect(model.tags.count == 2 && model.input.isEmpty)
        model.remove(NoteTag("work")!)
        #expect(library.store.tags(for: model.note.id).map(\.path) == ["ideas"])
    }

    @Test func keepsInvalidInput() throws {
        let model = try model(tags: [])
        model.input = "a//b"
        model.submit()
        #expect(model.input == "a//b" && model.tags.isEmpty)
        #expect(model.error == "Enter a tag name for each level.")
    }

    @Test func returnAddsTheHighlightedSuggestion() throws {
        let model = try model(tags: ["work"], known: ["work", "workshop", "homework"])
        #expect(!model.moveHighlight(by: 1))
        model.input = "wor"
        #expect(model.suggestions.map(\.path) == ["workshop", "homework"])
        #expect(model.moveHighlight(by: 1) && model.highlighted?.path == "workshop")
        #expect(model.moveHighlight(by: 1) && model.highlighted?.path == "homework")
        #expect(model.moveHighlight(by: 1) && model.highlighted == nil)
        #expect(model.moveHighlight(by: -1) && model.highlighted?.path == "homework")
        model.submit()
        #expect(model.tags.map(\.path) == ["work", "homework"])
        #expect(model.highlighted == nil)
        model.input = "works"
        #expect(model.moveHighlight(by: 1))
        model.input = "work2"
        model.submit()
        #expect(model.tags.last?.path == "work2")
    }
}

@MainActor
struct NoteLibrarySearchViewModelTests {
    @Test func selectsAndOpensResults() {
        let library = TestLibrary()
        library.add("# Boats"); library.add("# Trains\n\nNot boats")
        let model = NoteLibrarySearchViewModel(store: library.store, mode: .allNotes)
        model.query = " boats "
        #expect(model.results.count == 2)
        #expect(model.moveSelection(by: 1) && model.selectedIndex == 1)
        #expect(model.moveSelection(by: 1) && model.selectedIndex == 1)
        #expect(model.selectedResult?.id == model.results[1].id)
        #expect(model.queryInNote(for: model.results.first { $0.title == "Trains" }!) == "boats")
        model.query = "trains"
        #expect(model.selectedIndex == 0)
        model.query = "zzz"
        #expect(!model.moveSelection(by: 1) && model.selectedResult == nil)
        #expect(model.emptyMessage == "No matching notes")
        #expect(NoteLibrarySearchViewModel(store: TestLibrary().store, mode: .titles).emptyMessage == "No notes yet")
    }
}

@MainActor
struct DailyNoteDateViewModelTests {
    @Test func skipsTakenDaysAndMovesTheNote() throws {
        let library = TestLibrary(), today = DailyNoteDay()
        let id = try #require(library.store.openDailyNote())
        library.store.openDailyNote(for: today.adding(days: -1), selecting: false)
        let model = DailyNoteDateViewModel(store: library.store, note: library.store.notes.first { $0.id == id }!)
        #expect(!model.hasChanged && !model.isTodayTaken && model.isTaken(today.adding(days: -1)))
        model.moveSelection(by: -1)
        #expect(model.day == today.adding(days: -2) && model.hasChanged)
        let month = model.month
        model.showMonth(offset: 1)
        #expect(model.month == month.adding(1))
        #expect(model.save())
        #expect(library.store.dailyNoteDay(for: id) == today.adding(days: -2))
    }

    @Test func reportsADayTakenMeanwhile() throws {
        let library = TestLibrary(), today = DailyNoteDay()
        let id = try #require(library.store.openDailyNote())
        let model = DailyNoteDateViewModel(store: library.store, note: library.store.notes.first { $0.id == id }!)
        model.select(today.adding(days: 2))
        library.store.openDailyNote(for: today.adding(days: 2), selecting: false)
        #expect(!model.save())
        #expect(model.message == "This day already has a daily note.")
        model.select(today)
        #expect(model.message == today.title(in: .systemWeekday))
    }
}

@MainActor
struct SettingsViewModelTests {
    @Test func fontsAreFilteredAndApplied() {
        let preferences = EditorPreferences(defaults: TestDefaults())
        let model = FontPickerViewModel(preferences: preferences, role: .heading)
        model.search = "georg"
        #expect(model.families == ["Georgia"])
        model.family = "Georgia"
        model.weightID = "missing"
        #expect(model.weightID == nil)
        model.weightID = model.weights.last?.id
        #expect(preferences.weightID(for: .heading) == model.weights.last?.id)
        for _ in 0..<50 where model.canDecreaseSize { model.changeSize(by: -1) }
        #expect(model.size == 12 && !model.canDecreaseSize)
    }

    @Test func iconSettingsAreSavedAndReported() {
        let defaults = TestDefaults(), model = DesktopSettingsViewModel(defaults: defaults)
        var changes: [String] = []
        model.onDockIconChange = { changes.append("dock") }
        model.onMenuBarIconChange = { changes.append("menu bar") }
        model.hidesDockIcon = true
        model.hidesMenuBarIcon = true
        #expect(changes == ["dock", "menu bar"])
        #expect(DesktopSettingsViewModel(defaults: defaults).hidesDockIcon && DesktopSettingsViewModel(defaults: defaults).hidesMenuBarIcon)
        #expect(model.setShortcut(DesktopAction.openEditor.defaultShortcut, for: .newMiniNote)?.contains("already assigned") == true)
    }
}
