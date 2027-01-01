import Foundation

struct NoteFolder: Codable, Identifiable {
    let id: UUID
    var name: String
    var parentID: UUID? = nil
    var color: String? = nil

    var iconColor: SidebarIconColor? { color.flatMap(SidebarIconColor.init(rawValue:)) }
}
