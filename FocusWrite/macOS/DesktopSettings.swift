#if os(macOS)
import AppKit
import Carbon.HIToolbox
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

private struct ShortcutRecordingSheet: View {
    let desktop: DesktopController
    let action: DesktopAction
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    private var palette: EditorPalette { desktop.preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(action.rawValue)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Press a key combination that includes Control, Option, or Command.")
                .foregroundStyle(palette.secondary)
            if let error {
                Text(error).foregroundStyle(palette.ink)
            }

            HStack {
                Button("Use Default") { save(action.defaultShortcut) }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 350)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .background {
            ShortcutInputView { event in
                if event.keyCode == UInt16(kVK_Escape), event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                    dismiss()
                } else if let shortcut = DesktopShortcut.capture(event) {
                    save(shortcut)
                } else {
                    error = "Use a modifier and another key."
                }
            }
        }
        .onAppear { desktop.shortcutInput = save }
        .onDisappear { desktop.shortcutInput = nil }
    }

    private func save(_ shortcut: DesktopShortcut) {
        error = desktop.setShortcut(shortcut, for: action)
        if error == nil { dismiss() }
    }
}

private struct ShortcutInputView: NSViewRepresentable {
    let onKey: (NSEvent) -> Void

    func makeNSView(context: Context) -> InputView { InputView() }

    func updateNSView(_ view: InputView, context: Context) {
        view.onKey = onKey
    }

    static func dismantleNSView(_ view: InputView, coordinator: ()) { view.removeMonitor() }

    final class InputView: NSView {
        var onKey: ((NSEvent) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let handled = MainActor.assumeIsolated {
                    guard let self, let window = self.window, event.window === window,
                          let onKey = self.onKey else { return false }
                    if !event.isARepeat { onKey(event) }
                    return true
                }
                return handled ? nil : event
            }
        }

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
#endif
