import Foundation

enum NoteScope: Equatable {
    case all, daily, inbox, folder(UUID), tag(NoteTag), archive, trash
}
