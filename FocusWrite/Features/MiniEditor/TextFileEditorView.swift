#if os(macOS)
import AppKit
import SwiftUI

struct TextFileEditorView: View {
    let content: TextFileDocument.Content
    let directory: URL
    let preferences: EditorPreferences
    let openNoteLink: (String, String?) -> Void
    let onChange: (String) -> Void

    var body: some View {
        MiniWritingSurface(source: content.text, imageDirectory: directory, preferences: preferences,
                           openNoteLink: openNoteLink, onChange: onChange)
            .miniEditorStyle(preferences.theme)
    }
}
#endif
