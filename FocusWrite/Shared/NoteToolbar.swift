import SwiftUI

/// How much the toolbar can show while the search field is open. Only the toolbar reads this, so resizing the editor doesn't
/// update the rest of the window.
@MainActor
@Observable
final class NoteToolbarRoom {
    struct Fit: Equatable {
        var showsOptions = true
        var findField = NoteFindBar.Size.full

        init() {}

        /// The space left for the search field and the writing options.
        init(available: CGFloat) {
            showsOptions = available >= 430
            findField = available >= 300 ? .full : available >= 240 ? .medium : .small
        }
    }

    var fit = Fit()
}

/// The search and writing options of a note. On macOS, searching the note expands the search button into a field.
struct NoteToolbar<Search: View>: ToolbarContent {
    let preferences: EditorPreferences
    let finder: NoteFindSession
    let room: NoteToolbarRoom
    var showsNoteTools = true
    @ViewBuilder let search: Search

    private var showsFindField: Bool {
        #if os(macOS)
        showsNoteTools && finder.isPresented
        #else
        false
        #endif
    }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            search
            if showsFindField {
                NoteFindBar(finder: finder, palette: preferences.theme.palette, size: room.fit.findField)
                    .frame(width: room.fit.findField.width)
            }
        }
        if showsNoteTools, !showsFindField || room.fit.showsOptions {
            // Gives the items on each side their own glass.
            if #available(macOS 26, iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                ParagraphFocusToggle(preferences: preferences)
                TypewriterToggle(preferences: preferences)
                Menu { WritingWidthPicker(preferences: preferences) } label: {
                    Lucide.label("Writing Width", "ruler-dimension-line")
                }
                .menuIndicator(.hidden)
                .help("Writing Width")
                .accessibilityValue(preferences.width.rawValue)
            }
        }
    }
}

struct ParagraphFocusToggle: View {
    @Bindable var preferences: EditorPreferences

    var body: some View {
        Toggle(isOn: $preferences.dimsParagraphs) { Lucide.label("Paragraph Focus", "focus") }
            .help("Paragraph Focus")
    }
}

struct TypewriterToggle: View {
    @Bindable var preferences: EditorPreferences

    var body: some View {
        Toggle(isOn: $preferences.typewriterMode) {
            Label { Text("Typewriter Mode") } icon: { TypewriterIcon.image }
        }
        .help("Typewriter Mode")
    }
}

struct WritingWidthPicker: View {
    @Bindable var preferences: EditorPreferences

    var body: some View {
        Picker("Writing Width", selection: $preferences.width) {
            ForEach(WritingWidth.allCases) { width in
                Text(width.rawValue).tag(width)
            }
        }
        .pickerStyle(.inline)
    }
}

private struct TypewriterIcon: Shape {
    static var image: Image {
        Image(size: CGSize(width: 16, height: 16)) { context in
            let path = TypewriterIcon().path(in: CGRect(x: 0, y: 0, width: 16, height: 16))
            context.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        }
        .renderingMode(.template)
    }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 18
        let transform = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: rect.midX - 9 * scale, y: rect.midY - 9 * scale))
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 7))
        path.addLine(to: CGPoint(x: 5, y: 1.5))
        path.addLine(to: CGPoint(x: 13, y: 1.5))
        path.addLine(to: CGPoint(x: 13, y: 7))
        path.move(to: CGPoint(x: 7, y: 4))
        path.addLine(to: CGPoint(x: 11, y: 4))
        path.addRoundedRect(in: CGRect(x: 1.5, y: 7, width: 15, height: 9.5), cornerSize: CGSize(width: 2, height: 2))
        for x in [5, 9, 13] {
            path.move(to: CGPoint(x: Double(x), y: 10.5))
            path.addLine(to: CGPoint(x: Double(x) + 0.6, y: 10.5))
        }
        path.move(to: CGPoint(x: 6, y: 13.5))
        path.addLine(to: CGPoint(x: 12, y: 13.5))
        return path.applying(transform)
    }
}
