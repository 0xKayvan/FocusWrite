import Foundation

enum NoteStatus: Codable, Equatable {
    case active, archived
    case trashed(deletedAt: Date, wasArchived: Bool)

    var deletedAt: Date? {
        guard case .trashed(let date, _) = self else { return nil }
        return date
    }
}
