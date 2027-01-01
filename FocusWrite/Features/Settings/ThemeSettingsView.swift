import SwiftUI

struct ThemeSettingsView: View {
    let preferences: EditorPreferences

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 10)], spacing: 10) {
            ForEach(EditorTheme.allCases) { theme in
                themeChoice(theme)
            }
        }
    }

    private func themeChoice(_ theme: EditorTheme) -> some View {
        let sample = theme.palette
        let isSelected = preferences.theme == theme
        return Button {
            preferences.theme = theme
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 0) {
                    palettePreview(EditorPalette(light: sample.light), sidebar: EditorPalette(light: theme.browserPalette.light))
                    if let dark = sample.dark {
                        let darkSample = EditorPalette(light: dark)
                        palettePreview(darkSample, sidebar: darkSample)
                    }
                }
                .frame(height: 47)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7).strokeBorder(sample.rule)
                }
                .accessibilityHidden(true)

                HStack(spacing: 4) {
                    Text(theme.rawValue)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isSelected {
                        Lucide.image("check")
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            }
            .padding(6)
            .background(palette.sidebar, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? palette.accent : palette.rule, lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func palettePreview(_ sample: EditorPalette, sidebar: EditorPalette) -> some View {
        HStack(spacing: 0) {
            sidebar.sidebar
                .frame(width: 18)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(sidebar.selected)
                        .frame(height: 7)
                        .padding(.horizontal, 3)
                        .padding(.top, 8)
                }
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(sample.accent).frame(maxWidth: 23).frame(height: 3)
                Capsule().fill(sample.ink).frame(height: 2)
                Capsule().fill(sample.secondary).frame(maxWidth: 34).frame(height: 2)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // Without a shape, the system rounds the corners and what is behind them shows through.
            .background(sample.paper, in: Rectangle())
        }
    }
}
