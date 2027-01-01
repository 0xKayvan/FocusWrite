import Foundation
import Observation

enum WritingWidth: String, CaseIterable, Identifiable {
    case narrow = "Narrow"
    case medium = "Medium"
    case wide = "Wide"

    var id: Self { self }

    var points: CGFloat {
        switch self {
        case .narrow: 440
        case .medium: 620
        case .wide: 880
        }
    }

    var columnFraction: CGFloat {
        switch self {
        case .narrow: 0.78
        case .medium: 0.90
        case .wide: 1
        }
    }
}

enum WritingDirection: String, CaseIterable, Identifiable {
    case automatic = "Automatic"
    case leftToRight = "Left to Right"
    case rightToLeft = "Right to Left"

    var id: Self { self }
}

enum WritingFontRole: String, CaseIterable, Identifiable {
    case body = "Body"
    case heading = "Headings"
    case code = "Code Blocks"

    var id: Self { self }
    var minimumSize: Double { self == .heading ? 12 : 11 }

    fileprivate func validatedSize(_ size: Double?) -> Double? {
        guard let size, size.isFinite else { return nil }
        return max(minimumSize, size)
    }

    fileprivate func defaultSize(bodySize: Double = 16) -> Double {
        self == .heading ? (bodySize * 1.5).rounded() : bodySize
    }

    var pickerTitle: String {
        switch self {
        case .body: "Body Font"
        case .heading: "Heading Font"
        case .code: "Code Block Font"
        }
    }
}

@MainActor
@Observable
final class EditorPreferences {
    static let systemMonospace = "System Monospace"
    private static let defaultWritingFont = "Avenir Next"

    var width: WritingWidth {
        didSet { defaults.set(width.rawValue, forKey: "writingWidth") }
    }
    var writingDirection: WritingDirection {
        didSet { defaults.set(writingDirection.rawValue, forKey: "writingDirection") }
    }
    var dailyNoteDateFormat: DailyNoteDateFormat {
        didSet { defaults.set(dailyNoteDateFormat.rawValue, forKey: DailyNoteDateFormat.defaultsKey) }
    }
    var fontFamily: String {
        didSet { defaults.set(fontFamily, forKey: "writingFont") }
    }
    var fontSize: Double {
        didSet { defaults.set(fontSize, forKey: "writingFontSize") }
    }
    private var bodyWeightID: String? {
        didSet { defaults.set(bodyWeightID, forKey: "writingFontWeight") }
    }
    var headingFontFamily: String {
        didSet { defaults.set(headingFontFamily, forKey: "headingFont") }
    }
    var headingFontSize: Double {
        didSet { defaults.set(headingFontSize, forKey: "headingFontSize") }
    }
    private var headingWeightID: String? {
        didSet { defaults.set(headingWeightID, forKey: "headingFontWeight") }
    }
    var codeFontFamily: String {
        didSet { defaults.set(codeFontFamily, forKey: "codeFont") }
    }
    var codeFontSize: Double {
        didSet { defaults.set(codeFontSize, forKey: "codeFontSize") }
    }
    private var codeWeightID: String? {
        didSet { defaults.set(codeWeightID, forKey: "codeFontWeight") }
    }
    var theme: EditorTheme {
        didSet { defaults.set(theme.rawValue, forKey: "editorTheme") }
    }
    var showsSidebar: Bool {
        didSet {
            guard showsSidebar != oldValue else { return }
            defaults.set(showsSidebar, forKey: "showsSidebar")
            hidesContents = !showsSidebar
        }
    }
    var showsLibrarySidebar: Bool {
        didSet { defaults.set(showsLibrarySidebar, forKey: "showsLibrarySidebar") }
    }
    /// The saved widths at launch. The split view starts from these. Giving it each newly saved width would make it lay out
    /// its columns again.
    let initialLibraryWidth: CGFloat
    let initialNoteListWidth: CGFloat
    var librarySidebarWidth: CGFloat {
        didSet { defaults.set(Double(librarySidebarWidth), forKey: "librarySidebarWidth") }
    }
    var noteListSidebarWidth: CGFloat {
        didSet { defaults.set(Double(noteListSidebarWidth), forKey: "noteListSidebarWidth") }
    }
    var compactNoteList: Bool {
        didSet { defaults.set(compactNoteList, forKey: "compactNoteList") }
    }
    var noteListSort: NoteListSort {
        didSet { defaults.set(noteListSort.rawValue, forKey: "noteListSort") }
    }
    var showsContents: Bool {
        didSet { defaults.set(showsContents, forKey: "showsContents") }
    }
    /// Hiding the sidebars also hides the table of contents. `showsContents` stays as it was, so showing them restores it.
    var hidesContents: Bool {
        didSet { defaults.set(hidesContents, forKey: "hidesContents") }
    }
    var dimsParagraphs: Bool {
        didSet { defaults.set(dimsParagraphs, forKey: "dimsParagraphs") }
    }
    var typewriterMode: Bool {
        didSet { defaults.set(typewriterMode, forKey: "typewriterMode") }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        width = defaults.string(forKey: "writingWidth").flatMap(WritingWidth.init(rawValue:)) ?? .medium
        writingDirection = defaults.string(forKey: "writingDirection").flatMap(WritingDirection.init(rawValue:)) ?? .automatic
        dailyNoteDateFormat = .saved(in: defaults)
        let bodyFamily = defaults.string(forKey: "writingFont") ?? Self.defaultWritingFont
        let bodySize = WritingFontRole.body.validatedSize(defaults.object(forKey: "writingFontSize") as? Double)
            ?? WritingFontRole.body.defaultSize()
        fontFamily = bodyFamily
        fontSize = bodySize
        bodyWeightID = defaults.string(forKey: "writingFontWeight")
        let headingFamily = defaults.string(forKey: "headingFont") ?? Self.defaultWritingFont
        let headingSize = WritingFontRole.heading.validatedSize(defaults.object(forKey: "headingFontSize") as? Double)
            ?? WritingFontRole.heading.defaultSize(bodySize: bodySize)
        let codeSize = WritingFontRole.code.validatedSize(defaults.object(forKey: "codeFontSize") as? Double)
            ?? WritingFontRole.code.defaultSize(bodySize: bodySize)
        headingFontFamily = headingFamily
        headingFontSize = headingSize
        headingWeightID = defaults.string(forKey: "headingFontWeight")
        codeFontFamily = defaults.string(forKey: "codeFont") ?? Self.systemMonospace
        codeFontSize = codeSize
        codeWeightID = defaults.string(forKey: "codeFontWeight")
        if defaults.object(forKey: "headingFont") == nil { defaults.set(headingFamily, forKey: "headingFont") }
        if defaults.object(forKey: "headingFontSize") == nil { defaults.set(headingSize, forKey: "headingFontSize") }
        if defaults.object(forKey: "codeFontSize") == nil { defaults.set(codeSize, forKey: "codeFontSize") }
        theme = defaults.string(forKey: "editorTheme").flatMap(EditorTheme.init(savedValue:)) ?? .system
        let showsNotes = defaults.object(forKey: "showsSidebar") as? Bool ?? true
        showsSidebar = showsNotes
        showsLibrarySidebar = defaults.object(forKey: "showsLibrarySidebar") as? Bool ?? showsNotes
        let libraryWidth = defaults.double(forKey: "librarySidebarWidth")
        initialLibraryWidth = libraryWidth.isFinite && libraryWidth > 0 ? libraryWidth : 182
        librarySidebarWidth = initialLibraryWidth
        let notesWidth = defaults.double(forKey: "noteListSidebarWidth")
        initialNoteListWidth = notesWidth.isFinite && notesWidth > 0 ? notesWidth : 224
        noteListSidebarWidth = initialNoteListWidth
        compactNoteList = defaults.bool(forKey: "compactNoteList")
        noteListSort = defaults.string(forKey: "noteListSort").flatMap(NoteListSort.init(rawValue:)) ?? .edited
        showsContents = defaults.object(forKey: "showsContents") as? Bool ?? true
        hidesContents = defaults.bool(forKey: "hidesContents")
        dimsParagraphs = defaults.bool(forKey: "dimsParagraphs")
        typewriterMode = defaults.bool(forKey: "typewriterMode")
    }

    func changeFontSizes(by amount: Double) {
        for role in WritingFontRole.allCases {
            setSize(size(for: role) + amount, for: role)
        }
    }

    func resetFontSizes() {
        for role in WritingFontRole.allCases {
            setSize(role.defaultSize(), for: role)
        }
    }

    func family(for role: WritingFontRole) -> String {
        switch role {
        case .body: fontFamily
        case .heading: headingFontFamily
        case .code: codeFontFamily
        }
    }

    func setFamily(_ family: String, for role: WritingFontRole) {
        guard family != self.family(for: role) else { return }
        setWeightID(nil, for: role)
        switch role {
        case .body: fontFamily = family
        case .heading: headingFontFamily = family
        case .code: codeFontFamily = family
        }
    }

    func weightID(for role: WritingFontRole) -> String? {
        switch role {
        case .body: bodyWeightID
        case .heading: headingWeightID
        case .code: codeWeightID
        }
    }

    func setWeightID(_ id: String?, for role: WritingFontRole) {
        switch role {
        case .body: bodyWeightID = id
        case .heading: headingWeightID = id
        case .code: codeWeightID = id
        }
    }

    func size(for role: WritingFontRole) -> Double {
        switch role {
        case .body: fontSize
        case .heading: headingFontSize
        case .code: codeFontSize
        }
    }

    func setSize(_ size: Double, for role: WritingFontRole) {
        guard let size = role.validatedSize(size) else { return }
        switch role {
        case .body: fontSize = size
        case .heading: headingFontSize = size
        case .code: codeFontSize = size
        }
    }
}
