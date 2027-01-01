#if os(macOS)
import AppKit
import SwiftUI

extension View {
    func miniEditorStyle(_ theme: EditorTheme) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.palette.paper.ignoresSafeArea())
            .foregroundStyle(theme.palette.ink)
            .tint(theme.palette.accent)
            .preferredColorScheme(theme.colorScheme)
    }
}
#endif
