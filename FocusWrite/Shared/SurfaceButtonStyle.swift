import SwiftUI

struct SurfaceButtonStyle: ButtonStyle {
    let palette: EditorPalette
    var isActive = false
    var highlightVerticalOutset: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive || configuration.isPressed ? palette.selected : .clear)
                    .padding(.vertical, -highlightVerticalOutset)
            }
    }
}
