import SwiftUI

struct DisclosureButton: View {
    let name: String
    let palette: EditorPalette
    @Binding var isExpanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : LibraryLayout.branchAnimation) { isExpanded.toggle() }
        } label: {
            Lucide.image("chevron-right", size: 12)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .foregroundStyle(palette.secondary)
                .frame(width: SidebarBranch.disclosureWidth, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette))
        .accessibilityLabel(isExpanded ? "Collapse \(name)" : "Expand \(name)")
    }
}
