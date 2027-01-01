import Foundation

enum NoteListSort: String, CaseIterable {
    case edited = "Edit Date"
    case created = "Creation Date"
    case title = "Title"

    func sorted(_ notes: [Note]) -> [Note] {
        switch self {
        case .edited, .created:
            let date = self == .edited ? \Note.modified : \Note.created
            return notes.sorted {
                $0[keyPath: date] == $1[keyPath: date] ? $0.id.uuidString < $1.id.uuidString :
                    $0[keyPath: date] > $1[keyPath: date]
            }
        case .title:
            return notes.map { (note: $0, title: $0.title) }.sorted {
                let comparison = $0.title.localizedStandardCompare($1.title)
                return comparison == .orderedSame ? $0.note.id.uuidString < $1.note.id.uuidString : comparison == .orderedAscending
            }.map(\.note)
        }
    }
}
