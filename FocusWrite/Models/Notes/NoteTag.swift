import Foundation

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
