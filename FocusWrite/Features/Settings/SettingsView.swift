import SwiftUI

struct SettingsView: View {
    let preferences: EditorPreferences
    #if os(macOS)
    let desktop: DesktopSettingsViewModel
    #endif
    #if os(macOS)
    @State private var selection: SettingsSection? = .theme
    #else
    @State private var selection: SettingsSection?
    #endif
    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label { Text(section.rawValue) } icon: { Lucide.image(section.icon) }
                    .tag(section)
            }
            .navigationTitle("Settings")
            #if os(macOS)
            .navigationSplitViewColumnWidth(170)
            .toolbar(removing: .sidebarToggle)
            #else
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { doneButton }
            #endif
        } detail: {
            if let selection {
                page(for: selection)
                    .id(selection)
                    .navigationTitle(selection.rawValue)
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { doneButton }
                    #endif
            }
        }
        #if os(macOS)
        .frame(width: 640, height: 420)
        .containerBackground(palette.paper, for: .window)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .preferredColorScheme(preferences.theme.colorScheme)
    }

    #if os(iOS)
    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }
    #endif

    private func page(for section: SettingsSection) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch section {
                case .theme: ThemeSettingsView(preferences: preferences)
                case .fonts: FontSettingsView(preferences: preferences)
                case .writing: WritingSettingsView(preferences: preferences)
                case .focus: FocusSettingsView(preferences: preferences)
                #if os(macOS)
                case .general: DesktopGeneralSettingsView(desktop: desktop, palette: palette)
                #endif
                case .shortcuts:
                    #if os(macOS)
                    ShortcutSettingsView(palette: palette, desktop: desktop)
                    #else
                    ShortcutSettingsView(palette: palette)
                    #endif
                case .about: AboutSettingsView(palette: palette)
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.paper.ignoresSafeArea())
    }
}
