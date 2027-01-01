import SwiftUI

struct FontSettingsView: View {
    let preferences: EditorPreferences
    @State private var fontRole: WritingFontRole?

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(WritingFontRole.allCases) { role in
                LabeledContent(role.rawValue) {
                    Button {
                        fontRole = role
                    } label: {
                        HStack(spacing: 5) {
                            Text(preferences.family(for: role))
                                .lineLimit(1)
                            Text("\(preferences.size(for: role), format: .number.precision(.fractionLength(0...2))) pt")
                                .monospacedDigit()
                                .foregroundStyle(palette.secondary)
                                .fixedSize()
                        }
                    }
                }
                if role != .code { Divider().overlay(palette.rule) }
            }
        }
        .sheet(item: $fontRole) { role in
            FontPicker(preferences: preferences, role: role)
        }
    }
}
