import SwiftUI

/// Space at the top and bottom of the editor that bars cover.
struct VerticalInsets: Equatable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0

    /// The keyboard already shortens the editor on iOS, so only the top bar covers it there.
    #if os(macOS)
    static let edges: Edge.Set = [.top, .bottom]
    #else
    static let edges: Edge.Set = .top
    #endif
}

/// Fades text out behind the bars, as system scroll views do. The editor's text view doesn't get that effect itself.
private struct BarFade: View {
    let color: Color
    let insets: VerticalInsets
    private let fade: CGFloat = 14

    var body: some View {
        VStack(spacing: 0) {
            if insets.top > 0 {
                LinearGradient(stops: stops(height: insets.top + fade), startPoint: .top, endPoint: .bottom)
                    .frame(height: insets.top + fade)
            }
            Spacer(minLength: 0)
            if insets.bottom > 0, VerticalInsets.edges.contains(.bottom) {
                LinearGradient(stops: stops(height: insets.bottom + fade), startPoint: .bottom, endPoint: .top)
                    .frame(height: insets.bottom + fade)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func stops(height: CGFloat) -> [Gradient.Stop] {
        [.init(color: color, location: 0),
         .init(color: color.opacity(0.95), location: 1 - fade / height),
         .init(color: color.opacity(0), location: 1)]
    }
}

extension View {
    func barFade(_ color: Color, insets: VerticalInsets) -> some View {
        overlay { BarFade(color: color, insets: insets) }
    }

    /// Adds a bar that content scrolls behind, with the system's scroll edge effect where it is available.
    @ViewBuilder func bar(edge: VerticalEdge, @ViewBuilder content: () -> some View) -> some View {
        if #available(macOS 26, iOS 26, *) {
            safeAreaBar(edge: edge, spacing: 0, content: content)
        } else {
            safeAreaInset(edge: edge, spacing: 0, content: content)
        }
    }

    /// A menu that floats above the text.
    @ViewBuilder func floatingSurface(_ palette: EditorPalette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        if #available(macOS 26, iOS 26, *) {
            clipShape(shape).glassEffect(.regular, in: shape)
        } else {
            background(palette.paper, in: shape)
                .overlay { shape.strokeBorder(palette.rule) }
                .shadow(color: .black.opacity(0.13), radius: 11, x: 0, y: 3)
        }
    }
}
