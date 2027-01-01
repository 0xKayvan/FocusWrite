import SwiftUI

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
