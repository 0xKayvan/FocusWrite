import SwiftUI

struct HeadingContentsView: View {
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
                                        Lucide.image(isCollapsed ? "chevron-right" : "chevron-down", size: 12)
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
    }

    private func layoutDirection(for title: String) -> LayoutDirection {
        switch writingDirection {
        case .leftToRight: .leftToRight
        case .rightToLeft: .rightToLeft
        case .automatic: WritingParagraphs.naturalDirection(in: title) == .rightToLeft ? .rightToLeft : .leftToRight
        }
    }
}
