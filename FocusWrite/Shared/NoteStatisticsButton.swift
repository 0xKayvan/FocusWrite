import SwiftUI

struct NoteStatisticsButton: View {
    let note: Note
    let palette: EditorPalette
    @State private var showsStatistics = false

    var body: some View {
        let words = note.text.split(whereSeparator: \.isWhitespace).count
        Button { showsStatistics.toggle() } label: {
            Text(words == 1 ? "1 word" : "\(words.formatted()) words")
                .monospacedDigit()
                .padding(.horizontal, 4)
                .frame(minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: showsStatistics))
        .help("Note Statistics")
        .accessibilityHint("Shows lines, characters, and dates")
        .popover(isPresented: $showsStatistics, arrowEdge: .bottom) {
            let lines = note.text.isEmpty ? 0 : note.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
            VStack(alignment: .leading, spacing: 9) {
                LabeledContent("Lines", value: lines.formatted())
                LabeledContent("Characters", value: note.text.count.formatted())
                LabeledContent("Created", value: note.created.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Edited", value: note.modified.formatted(date: .abbreviated, time: .shortened))
            }
            .font(.subheadline)
            .monospacedDigit()
            .padding(16)
            .frame(minWidth: 240)
            .foregroundStyle(palette.ink)
            .background(palette.paper)
            #if os(iOS)
            .presentationCompactAdaptation(.popover)
            #endif
        }
    }
}
