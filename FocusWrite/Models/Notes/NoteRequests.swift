import Foundation

struct NoteHeadingRequest: Equatable {
    let id = UUID()
    let noteID: UUID
    let heading: String
}

struct NoteFindRequest: Equatable {
    let id = UUID()
    let noteID: UUID
    let query: String
}
