import SwiftUI

struct AboutSettingsView: View {
    let palette: EditorPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FocusWrite")
                .font(.title.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("Version \(version)")
                    .foregroundStyle(palette.secondary)
            }

            if let repository = URL(string: "https://github.com/0xKayvan/FocusWrite") {
                Link(destination: repository) {
                    Lucide.label("github.com/0xKayvan/FocusWrite", "external-link")
                        .foregroundStyle(palette.accent)
                }
                .accessibilityHint("Opens the FocusWrite repository on GitHub")
            }
        }
    }
}
