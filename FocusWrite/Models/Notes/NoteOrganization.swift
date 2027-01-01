import Foundation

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
