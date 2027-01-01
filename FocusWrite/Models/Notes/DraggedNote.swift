import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct DraggedNote: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: UTType(exportedAs: "xyz.kayvan.focuswrite.note-reference", conformingTo: .data))
            .visibility(.ownProcess)
    }
}
