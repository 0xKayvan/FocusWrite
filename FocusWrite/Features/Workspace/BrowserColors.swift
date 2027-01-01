import SwiftUI

struct BrowserColors: ViewModifier {
    let theme: EditorTheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.browserPalette.ink)
            .tint(theme.browserPalette.accent)
            .environment(\.colorScheme, theme.browserColorScheme ?? colorScheme)
    }
}
