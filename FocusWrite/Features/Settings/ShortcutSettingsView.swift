import SwiftUI

struct ShortcutSettingsView: View {
    let palette: EditorPalette
    #if os(macOS)
    let desktop: DesktopSettingsViewModel
    #endif

    private let up = KeyboardShortcut(.upArrow, modifiers: [])
    private let down = KeyboardShortcut(.downArrow, modifiers: [])
    private let enter = KeyboardShortcut(.return, modifiers: [])
    private let escape = KeyboardShortcut(.escape, modifiers: [])

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            #if os(macOS)
            group("Global") {
                DesktopShortcutSettingsView(desktop: desktop, palette: palette)
            }
            #endif

            ForEach(WritingShortcut.Group.allCases, id: \.self) { category in
                group(category.rawValue) {
                    if category == .editing {
                        row("Undo", .noteUndo)
                        row("Redo", .noteRedo)
                    }
                    ForEach(WritingShortcut.bindings.filter { $0.action.group == category }, id: \.action) { binding in
                        row(binding.action.title, binding.shortcut)
                    }
                }
            }

            group("Workspace") {
                #if os(macOS)
                ForEach(DesktopCommandShortcut.allCases, id: \.self) { action in
                    row(action.rawValue, action.shortcut)
                }
                #endif
                row("Close Font Picker", .defaultAction)
            }

            group("Find Bar") {
                row("Find Next Match", enter)
                row("Close Find", escape)
            }

            group("Note Search and Quick Open") {
                row("Select Previous Result", up)
                row("Select Next Result", down)
                row("Open Selected Note", enter)
                row("Close Search", escape)
            }

            group("Slash Commands") {
                row("Open Commands at the Start of a Line", KeyboardShortcut("/", modifiers: []))
                row("Select Previous Command", up)
                row("Select Next Command", down)
                #if os(macOS)
                row("Insert Selected Command", enter, KeyboardShortcut(.tab, modifiers: []))
                #else
                row("Insert Selected Command", enter)
                #endif
                row("Close Commands", escape)
            }
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(palette.rule)
            content()
        }
    }

    private func row(_ title: String, _ shortcuts: KeyboardShortcut...) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
            Spacer(minLength: 0)
            Text(shortcuts.map(\.displayLabel).joined(separator: " / "))
                .font(.subheadline.monospaced())
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(shortcuts.map(\.spokenLabel).joined(separator: " or "))
        }
        .frame(minHeight: 24)
        .accessibilityElement(children: .combine)
    }
}
