import Foundation

enum NoteScope: Equatable {
    case all, daily, unfiled, folder(UUID), tag(NoteTag), archive, trash
}
