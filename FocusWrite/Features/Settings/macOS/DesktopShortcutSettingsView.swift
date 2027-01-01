#if os(macOS)
import AppKit
import SwiftUI

struct DesktopShortcutSettingsView: View {
    let desktop: DesktopController
    @State private var recording: DesktopAction?

    private var palette: EditorPalette { desktop.preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(DesktopAction.allCases) { action in
                HStack(spacing: 12) {
                    Text(action.rawValue)
                    Spacer(minLength: 0)
                    Button {
                        recording = action
                    } label: {
                        Text(desktop.shortcut(for: action).label)
                            .monospaced()
                            .frame(minWidth: 62)
                    }
                    .accessibilityLabel("Change \(action.rawValue) Shortcut")
                    .accessibilityValue(desktop.shortcut(for: action).label)
                }
                if desktop.unavailableShortcuts.contains(action) {
                    Text("This shortcut is unavailable. Choose a different combination.")
                        .foregroundStyle(palette.secondary)
                }
                if action != .newMiniNote { Divider().overlay(palette.rule) }
            }
        }
        .sheet(item: $recording) { action in
            ShortcutRecordingSheet(desktop: desktop, action: action)
        }
    }
}
#endif
