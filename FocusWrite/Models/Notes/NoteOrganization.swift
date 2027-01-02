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

    /// Removes everything known about a deleted note.
    mutating func forgetNote(_ id: UUID) {
        setStatus(.active, for: id)
        placements.removeValue(forKey: id)
        tags.removeValue(forKey: id)
        dailyNotes?.removeValue(forKey: id)
    }

    // MARK: - Folders

    var sortedFolders: [NoteFolder] {
        folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The names of the folder and those it’s nested in, outermost first.
    func path(of folder: NoteFolder) -> String {
        var names = [folder.name]
        var seen = Set([folder.id])
        var parent = folder.parentID
        while let id = parent, seen.insert(id).inserted, let folder = folders.first(where: { $0.id == id }) {
            names.append(folder.name)
            parent = folder.parentID
        }
        return names.reversed().joined(separator: " / ")
    }

    mutating func addFolder(named name: String, in parentID: UUID?) throws -> NoteFolder {
        if let parentID, !folders.contains(where: { $0.id == parentID }) { throw NoteOrganizationError.missingParent }
        let folder = NoteFolder(id: UUID(), name: try validatedFolderName(name, in: parentID), parentID: parentID)
        folders.append(folder)
        return folder
    }

    /// Returns whether the name changed.
    mutating func renameFolder(_ id: UUID, to name: String) throws -> Bool {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return false }
        let name = try validatedFolderName(name, in: folders[index].parentID, excluding: id)
        guard folders[index].name != name else { return false }
        folders[index].name = name
        return true
    }

    /// Removes the folder and those nested in it, and returns all of them. Their notes move to the inbox.
    mutating func removeFolder(_ id: UUID) -> Set<UUID> {
        guard folders.contains(where: { $0.id == id }) else { return [] }
        var removed: Set<UUID> = [id]
        var pending = [id]
        while let parent = pending.popLast() {
            for child in folders where child.parentID == parent {
                if removed.insert(child.id).inserted { pending.append(child.id) }
            }
        }
        folders.removeAll { removed.contains($0.id) }
        placements = placements.filter { !removed.contains($0.value) }
        return removed
    }

    private func validatedFolderName(_ name: String, in parentID: UUID?, excluding id: UUID? = nil) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw NoteOrganizationError.emptyFolderName }
        guard !folders.contains(where: {
            $0.id != id && $0.parentID == parentID && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }) else { throw NoteOrganizationError.duplicateFolderName }
        return trimmed
    }
}
