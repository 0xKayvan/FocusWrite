import SwiftUI

@MainActor
@Observable
final class HeadingOutline {
    private(set) var headings: [MarkdownDocument.Heading] = []
    private(set) var collapsed = Set<Int>()
    private(set) var branches = Set<Int>()
    @ObservationIgnored private var source: String?
    @ObservationIgnored var jumpToHeading: ((Int) -> Void)?

    func update(_ headings: [MarkdownDocument.Heading], source: String) {
        let titled = headings.filter { !$0.title.isEmpty }
        let branches = Set(zip(titled, titled.dropFirst()).compactMap { heading, next -> Int? in
            next.level > heading.level && NSLocationInRange(next.id, heading.section) ? heading.id : nil
        })
        let surviving: Set<Int>
        if let previous = self.source, previous != source, !collapsed.isEmpty {
            let change = MarkdownDocument.SourceChange(from: previous, to: source)
            let idsByLocation = Dictionary(uniqueKeysWithValues: titled.map { ($0.location, $0.id) })
            surviving = Set(self.headings.filter { collapsed.contains($0.id) }.compactMap { heading in
                change.remap(heading.location).flatMap { idsByLocation[$0] } ?? change.remap(heading.id)
            })
        } else {
            surviving = collapsed
        }
        self.source = source
        let retained = surviving.intersection(branches)
        if collapsed != retained { collapsed = retained }
        if self.headings != titled { self.headings = titled }
        if self.branches != branches { self.branches = branches }
    }

    func toggleBranch(_ id: Int) {
        guard branches.contains(id) else { return }
        if !collapsed.insert(id).inserted { collapsed.remove(id) }
    }

    var visibleHeadings: [MarkdownDocument.Heading] {
        var hiddenUntil = 0
        return headings.filter { heading in
            guard heading.id >= hiddenUntil else { return false }
            if collapsed.contains(heading.id) { hiddenUntil = NSMaxRange(heading.section) }
            return true
        }
    }
}

struct OutlinedWritingSurface: View {
    let source: String
    let imageDirectory: URL
    let preferences: EditorPreferences
    let usesInlineContents: Bool
    @Binding var showsContentsSheet: Bool
    var headingRequest: NoteHeadingRequest?
    var openNoteLink: ((String, String?) -> Void)?
    var finder: NoteFindSession?
    var onShortcut: ((WritingShortcut) -> Bool)?
    let onChange: (String) -> Void

    @State private var outline = HeadingOutline()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        HStack(spacing: 0) {
            NoteWritingSurface(
                source: source, imageDirectory: imageDirectory, preferences: preferences,
                outline: outline, headingRequest: headingRequest, openNoteLink: openNoteLink,
                finder: finder, onShortcut: performShortcut, onChange: onChange
            )
            if usesInlineContents {
                sidebar
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: preferences.showsContents)
        .sheet(isPresented: $showsContentsSheet) {
            contents(close: { showsContentsSheet = false })
                .foregroundStyle(palette.ink)
                .tint(palette.accent)
                #if os(macOS)
                .frame(width: 320, height: 380)
                #endif
        }
    }

    private func performShortcut(_ shortcut: WritingShortcut) -> Bool {
        guard shortcut == .contents else { return onShortcut?(shortcut) ?? false }
        if usesInlineContents { preferences.showsContents.toggle() }
        else { showsContentsSheet.toggle() }
        return true
    }

    private var sidebar: some View {
        let width: CGFloat = 216
        let showsContents = preferences.showsContents
        return HStack(spacing: 0) {
            Rectangle().fill(palette.rule).frame(width: 1)
            contents()
        }
        .frame(width: width)
        .offset(x: showsContents ? 0 : width)
        .frame(width: showsContents ? width : 0, alignment: .trailing)
        .clipped()
        .allowsHitTesting(showsContents)
        .accessibilityHidden(!showsContents)
    }

    private func contents(close: (() -> Void)? = nil) -> some View {
        HeadingContentsView(outline: outline, palette: palette,
                            writingDirection: preferences.writingDirection, close: close) { heading in
            close?()
            outline.jumpToHeading?(heading.location)
        }
    }
}

private struct HeadingContentsView: View {
    let outline: HeadingOutline
    let palette: EditorPalette
    let writingDirection: WritingDirection
    let close: (() -> Void)?
    let select: (MarkdownDocument.Heading) -> Void

    private var rowHeight: CGFloat {
        #if os(macOS)
        28
        #else
        44
        #endif
    }

    var body: some View {
        let headings = outline.visibleHeadings
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Table of Contents")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let close {
                    Button("Done", action: close)
                        .keyboardShortcut(WritingShortcut.contents.keyboardShortcut)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 14)

            if headings.isEmpty {
                Text("No headings yet")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondary)
                    .padding(.horizontal, 15)
            } else {
                let topLevel = headings.map(\.level).min() ?? 1
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(headings) { heading in
                            HStack(spacing: 0) {
                                let isCollapsed = outline.collapsed.contains(heading.id)
                                if outline.branches.contains(heading.id) {
                                    Button {
                                        outline.toggleBranch(heading.id)
                                    } label: {
                                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(palette.secondary)
                                            .frame(width: 20, height: rowHeight)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                                    .accessibilityLabel(isCollapsed ? "Expand \(heading.title)" : "Collapse \(heading.title)")
                                    .help(isCollapsed ? "Show subheadings" : "Hide subheadings")
                                } else {
                                    Spacer().frame(width: 20)
                                }

                                Button {
                                    select(heading)
                                } label: {
                                    Text(heading.title)
                                        .font(.subheadline.weight(heading.level == topLevel ? .semibold : .regular))
                                        .foregroundStyle(heading.level == topLevel ? palette.ink : palette.secondary)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
                                        .padding(.horizontal, 4)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(SurfaceButtonStyle(palette: palette))
                                .accessibilityValue("Heading level \(heading.level)")
                                .help(heading.title)
                            }
                            .padding(.leading, CGFloat(heading.level - topLevel) * 11)
                            .environment(\.layoutDirection, layoutDirection(for: heading.title))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.sidebar)
    }

    private func layoutDirection(for title: String) -> LayoutDirection {
        switch writingDirection {
        case .leftToRight: .leftToRight
        case .rightToLeft: .rightToLeft
        case .automatic: WritingParagraphs.naturalDirection(in: title) == .rightToLeft ? .rightToLeft : .leftToRight
        }
    }
}
