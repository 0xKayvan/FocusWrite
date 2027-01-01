import Foundation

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
