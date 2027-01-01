#if os(macOS)
import AppKit
import ServiceManagement
import SwiftUI

struct DesktopGeneralSettingsView: View {
    @Bindable var desktop: DesktopController

    private var palette: EditorPalette { desktop.preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Hide Dock Icon", isOn: $desktop.hidesDockIcon)
            Divider().overlay(palette.rule)
            Toggle("Hide Menu Bar Icon", isOn: $desktop.hidesMenuBarIcon)
            Divider().overlay(palette.rule)
            Toggle("Launch at Login", isOn: Binding(get: { desktop.opensAtLogin }, set: desktop.setOpensAtLogin))

            if desktop.loginStatus == .requiresApproval {
                Text("Allow FocusWrite in Login Items to finish enabling Launch at Login.")
                    .foregroundStyle(palette.secondary)
                Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = desktop.loginError {
                Text(error).foregroundStyle(palette.secondary)
            }
        }
    }
}
#endif
