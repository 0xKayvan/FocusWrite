#if os(macOS)
import SwiftUI

/// The editor of a small window, with its own toolbar and the table of contents in a popover.
struct MiniWritingSurface: View {
    let source: String
    let imageDirectory: URL
    let preferences: EditorPreferences
    let openNoteLink: (String, String?) -> Void
    var onShortcut: ((WritingShortcut) -> Bool)?
    let onChange: (String) -> Void

    @State private var outline = HeadingOutline()
    @State private var finder = NoteFindSession()
    @State private var toolbarRoom = NoteToolbarRoom()
    @State private var showsContents = false

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        NoteWritingSurface(
            source: source, imageDirectory: imageDirectory, preferences: preferences,
            outline: outline, openNoteLink: openNoteLink, finder: finder, scrollsUnderBars: true,
            onShortcut: performShortcut, onChange: onChange
        )
        // The window controls and the table of contents take up the rest.
        .onGeometryChange(for: NoteToolbarRoom.Fit.self) { .init(available: $0.size.width - 140) } action: { toolbarRoom.fit = $0 }
        .toolbar {
            if #available(macOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            NoteToolbar(preferences: preferences, finder: finder, room: toolbarRoom) {
                Button {
                    finder.open()
                    finder.update(source: source)
                } label: {
                    Lucide.label("Find in Note", "search")
                }
                .keyboardShortcut(WritingShortcut.find.keyboardShortcut)
                .help("Find in Note")
            }
            if !finder.isPresented || toolbarRoom.fit.findField == .full {
                if #available(macOS 26, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) { contentsToggle }
            }
        }
    }

    private var contentsToggle: some View {
        Toggle(isOn: $showsContents) { Lucide.label("Table of Contents", "table-of-contents") }
            .keyboardShortcut(WritingShortcut.contents.keyboardShortcut)
            .help("Table of Contents")
            .popover(isPresented: $showsContents, arrowEdge: .bottom) {
                HeadingContentsView(outline: outline, palette: palette,
                                    writingDirection: preferences.writingDirection, close: nil) { heading in
                    showsContents = false
                    outline.jumpToHeading?(heading.location)
                }
                .frame(width: 260, height: 320)
                .foregroundStyle(palette.ink)
                .tint(palette.accent)
            }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        guard shortcut == .contents else { return onShortcut?(shortcut) ?? false }
        showsContents.toggle()
        return true
    }
}
#endif
