import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct DraggedNote: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: UTType(exportedAs: "xyz.kayvan.focuswrite.note-reference", conformingTo: .data))
            .visibility(.ownProcess)
    }
}

struct NoteFolder: Codable, Identifiable {
    let id: UUID
    var name: String
    var parentID: UUID? = nil
    var color: String? = nil

    var iconColor: SidebarIconColor? { color.flatMap(SidebarIconColor.init(rawValue:)) }
}

enum SidebarIconColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, teal, blue, purple, pink

    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// New tags take colors in this order, which keeps similar hues apart.
    static let assignmentOrder: [Self] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .red]
}

struct NoteTag: Hashable, Codable, Identifiable {
    let path: String
    var id: String { path.precomposedStringWithCanonicalMapping.lowercased() }
    var label: String { "#" + path }
    var name: String { path.split(separator: "/").last.map(String.init) ?? path }

    init?(_ input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        let parts = value.split(separator: "/", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard !parts.isEmpty, parts.allSatisfy({ part in
            !part.isEmpty && !part.contains("#") && part.rangeOfCharacter(from: .controlCharacters) == nil
        }) else { return nil }
        path = parts.joined(separator: "/")
    }

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        guard let tag = Self(value) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid tag path"))
        }
        self = tag
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(path)
    }

    /// This tag and the tags it's nested in, outermost first.
    var lineage: [NoteTag] {
        let parts = path.split(separator: "/")
        return parts.indices.compactMap { NoteTag(parts[...$0].joined(separator: "/")) }
    }

    func includes(_ tag: NoteTag) -> Bool {
        tag.id == id || tag.id.hasPrefix(id + "/")
    }

    /// The tags that match what was typed so far, best matches first: the start of the path, the start of a level, then anywhere.
    static func suggestions(for input: String, in tags: [NoteTag], limit: Int = 5) -> [NoteTag] {
        var query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.hasPrefix("#") { query.removeFirst() }
        guard !query.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var matches: [[NoteTag]] = [[], [], []]
        for tag in tags {
            if tag.path.range(of: query, options: options.union(.anchored)) != nil {
                matches[0].append(tag)
            } else if tag.path.range(of: "/" + query, options: options) != nil {
                matches[1].append(tag)
            } else if tag.path.range(of: query, options: options) != nil {
                matches[2].append(tag)
            }
        }
        return Array(matches.joined().prefix(limit))
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct NoteTagBranch: Identifiable {
    let tag: NoteTag
    let children: [NoteTagBranch]
    var id: NoteTag { tag }

    /// This tag and everything nested in it, in the order the sidebar shows them.
    var allTags: [NoteTag] { [tag] + children.flatMap(\.allTags) }

    static func tree(for tags: [NoteTag]) -> [Self] {
        func branches(_ paths: [[Substring]], under prefix: String) -> [Self] {
            let groups = Dictionary(grouping: paths.filter { !$0.isEmpty }) {
                $0[0].precomposedStringWithCanonicalMapping.lowercased()
            }
            return groups.values.compactMap { paths -> Self? in
                guard let first = paths.first?.first, let tag = NoteTag(prefix + first) else { return nil }
                let descendants = paths.map { Array($0.dropFirst()) }
                return Self(tag: tag, children: branches(descendants, under: tag.path + "/"))
            }
            .sorted { $0.tag.name.localizedStandardCompare($1.tag.name) == .orderedAscending }
        }
        return branches(tags.map { $0.path.split(separator: "/") }, under: "")
    }
}

enum NoteScope: Equatable {
    case all, daily, unfiled, folder(UUID), tag(NoteTag), archive, trash
}

enum NoteStatus: Codable, Equatable {
    case active, archived
    case trashed(deletedAt: Date, wasArchived: Bool)

    var deletedAt: Date? {
        guard case .trashed(let date, _) = self else { return nil }
        return date
    }
}

struct NoteOrganization: Codable {
    var folders: [NoteFolder] = []
    var placements: [UUID: UUID] = [:]
    var tags: [UUID: [NoteTag]] = [:]
    var statuses: [UUID: NoteStatus]?
    var tagIcons: [String: String]?
    var tagColors: [String: String]?
    var dailyNotes: [UUID: DailyNoteDay]?

    /// Gives each tag that no note uses yet the least used color. Tags already in use keep theirs, including the default.
    mutating func assignColors(toNewTagsIn added: [NoteTag]) {
        var known = Set(tags.values.joined().flatMap(\.lineage))
        var colors = tagColors ?? [:]
        for tag in added.flatMap(\.lineage) where known.insert(tag).inserted && colors[tag.id] == nil {
            let uses = Dictionary(grouping: colors.values, by: \.self).mapValues(\.count)
            colors[tag.id] = SidebarIconColor.assignmentOrder.min { uses[$0.rawValue, default: 0] < uses[$1.rawValue, default: 0] }?.rawValue
        }
        tagColors = colors.isEmpty ? nil : colors
    }

    mutating func setStatus(_ status: NoteStatus, for id: UUID) {
        if status == .active {
            statuses?.removeValue(forKey: id)
        } else {
            if statuses == nil { statuses = [:] }
            statuses?[id] = status
        }
    }
}

enum NoteOrganizationError: LocalizedError {
    case emptyFolderName, duplicateFolderName, missingParent, unavailable, noteNotSaved, trashExpired, dayTaken

    var errorDescription: String? {
        switch self {
        case .emptyFolderName: "Enter a folder name."
        case .duplicateFolderName: "A folder with that name already exists here."
        case .missingParent: "The parent folder is no longer available."
        case .unavailable: "FocusWrite couldn’t open the organization data for this library."
        case .noteNotSaved: "FocusWrite couldn’t save the latest changes to this note. Try saving again before moving it."
        case .trashExpired: "This note’s 30 days in Trash have expired."
        case .dayTaken: "This day already has a daily note."
        }
    }
}
