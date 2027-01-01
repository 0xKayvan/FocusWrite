import Foundation

enum NoteOrganizationError: LocalizedError {
    case emptyFolderName, duplicateFolderName, missingParent, unavailable, noteNotSaved, trashExpired, dayTaken

    var errorDescription: String? {
        switch self {
        case .emptyFolderName: "Enter a folder name."
        case .duplicateFolderName: "A folder with that name already exists here."
        case .missingParent: "The parent folder is no longer available."
        case .unavailable: "FocusWrite couldn’t open the organization data for this library."
        case .noteNotSaved: "FocusWrite couldn’t save the latest changes to this note. Try saving again before moving it."
        case .trashExpired: "This note’s 30 days in Trash have expired."
        case .dayTaken: "This day already has a daily note."
        }
    }
}
