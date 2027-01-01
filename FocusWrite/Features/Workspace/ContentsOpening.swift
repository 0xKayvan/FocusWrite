import Foundation

/// When the user last opened the table of contents. Not observed, because nothing on screen shows it.
@MainActor
final class ContentsOpening {
    var date: Date?
}
