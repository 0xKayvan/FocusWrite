#if os(macOS)
import AppKit
import SwiftUI

/// A Markdown or text file outside the library, edited in place.
final class TextFileDocument: NSDocument {
    @MainActor
    @Observable
    final class Content {
        fileprivate(set) var text = ""
        @ObservationIgnored fileprivate var file: TextFile?
    }

    let content = Content()

    override class var autosavesInPlace: Bool { true }

    // Reading and writing stay on the main thread because the document doesn’t opt into concurrency.
    override nonisolated func read(from data: Data, ofType typeName: String) throws {
        let file = try TextFile(data: data)
        MainActor.assumeIsolated {
            content.file = file
            if content.text != file.text { content.text = file.text }
        }
    }

    override nonisolated func data(ofType typeName: String) throws -> Data {
        MainActor.assumeIsolated { content.file?.data(for: content.text) ?? Data(content.text.utf8) }
    }

    override func writableTypes(for saveOperation: NSDocument.SaveOperationType) -> [String] {
        fileType.map { [$0] } ?? super.writableTypes(for: saveOperation)
    }

    override nonisolated func presentedItemDidChange() {
        super.presentedItemDidChange()
        Task { @MainActor [weak self] in self?.reloadIfChanged() }
    }

    /// Picks up edits made in another app. With unsaved edits here, the next save asks which version to keep.
    func reloadIfChanged() {
        guard !isDocumentEdited, let url = fileURL, let fileType, let known = fileModificationDate,
              let current = try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date,
              current != known else { return }
        try? revert(toContentsOf: url, ofType: fileType)
    }

    func updateText(_ text: String) {
        guard content.text != text else { return }
        content.text = text
        updateChangeCount(.changeDone)
    }
}

struct TextFileEditorView: View {
    let content: TextFileDocument.Content
    let directory: URL
    let preferences: EditorPreferences
    let openNoteLink: (String, String?) -> Void
    let onChange: (String) -> Void
    @State private var showsContentsSheet = false

    var body: some View {
        OutlinedWritingSurface(source: content.text, imageDirectory: directory, preferences: preferences,
                               usesInlineContents: false, showsContentsSheet: $showsContentsSheet,
                               openNoteLink: openNoteLink, onChange: onChange)
            .miniEditorStyle(preferences.theme)
    }
}
#endif
