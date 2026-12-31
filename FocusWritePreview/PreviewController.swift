import QuickLookUI
import SwiftUI

/// Shows Markdown files in Finder’s Quick Look with the editor’s renderer and saved appearance.
@objc(PreviewController)
final class PreviewController: NSViewController, QLPreviewingController {
    private static let sizeLimit = 250_000

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 820))
        preferredContentSize = view.frame.size
    }

    func preparePreviewOfFile(at url: URL) async throws {
        let file = try TextFile(data: Data(contentsOf: url))
        let isLong = file.text.utf16.count > Self.sizeLimit
        let text = isLong ? String(file.text.prefix(Self.sizeLimit)) + "\n\n…" : file.text
        let defaults = UserDefaults(suiteName: "xyz.kayvan.focuswrite") ?? .standard
        let preview = NSHostingView(rootView: FilePreview(
            text: text, directory: url.deletingLastPathComponent(), preferences: EditorPreferences(defaults: defaults)
        ))
        preview.sizingOptions = []
        preview.frame = view.bounds
        preview.autoresizingMask = [.width, .height]
        view.subviews = [preview]
    }
}

private struct FilePreview: View {
    let text: String
    let directory: URL
    let preferences: EditorPreferences

    var body: some View {
        FilePreviewText(text: text, directory: directory, preferences: preferences)
            .background(preferences.theme.palette.paper)
            .preferredColorScheme(preferences.theme.colorScheme)
            .environment(\.colorScheme, preferences.theme.colorScheme ?? systemColorScheme)
    }

    @Environment(\.colorScheme) private var systemColorScheme
}

private struct FilePreviewText: NSViewRepresentable {
    let text: String
    let directory: URL
    let preferences: EditorPreferences
    @Environment(\.colorScheme) private var colorScheme

    func makeNSView(context: Context) -> WritingScrollView {
        let view = WritingScrollView()
        view.showReadOnly(text, imageDirectory: directory)
        configure(view)
        return view
    }

    func updateNSView(_ view: WritingScrollView, context: Context) { configure(view) }

    private func configure(_ view: WritingScrollView) {
        view.configure(font: preferences.font, headingFont: preferences.headingFont, codeFont: preferences.codeFont,
                       width: preferences.width, theme: preferences.theme.resolved(for: colorScheme),
                       dimsParagraphs: false, typewriterMode: false, writingDirection: preferences.writingDirection)
    }
}
