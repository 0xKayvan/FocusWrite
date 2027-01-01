import SwiftUI

struct IconColorMenu: View {
    let icon: String
    let selected: SidebarIconColor?
    let palette: EditorPalette
    let choose: (SidebarIconColor?) -> Void

    var body: some View {
        Menu {
            Picker("Icon Color", selection: Binding(get: { selected }, set: { choose($0) })) {
                Lucide.label("Default", icon).tag(SidebarIconColor?.none)
                ForEach(SidebarIconColor.allCases) { color in
                    Label {
                        Text(color.title)
                    } icon: {
                        Lucide.image(icon, tint: palette.iconColor(color).cgColor)
                    }
                    .tag(Optional(color))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Lucide.label("Icon Color", "palette")
        }
        .labelStyle(.titleAndIcon)
    }
}
