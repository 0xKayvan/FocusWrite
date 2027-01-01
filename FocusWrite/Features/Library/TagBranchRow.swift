import SwiftUI

struct TagBranchRow: View {
    let branch: NoteTagBranch
    let model: LibraryViewModel
    let palette: EditorPalette
    var indentation: CGFloat = 0
    let reveal: (NoteTag) -> Void
    @State private var isExpanded = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selected: Bool { model.isOpen(.tag(branch.tag)) }
    private var iconColor: SidebarIconColor? { model.color(for: branch.tag) }

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
            ZStack(alignment: .trailing) {
                Button {
                    model.browse(.tag(branch.tag))
                } label: {
                    Label {
                        Text(branch.tag.name)
                    } icon: {
                        Lucide.image(model.icon(for: branch.tag))
                            .foregroundStyle(iconColor.map { Color(palette.iconColor($0)) }
                                             ?? (selected ? palette.accent : palette.ink))
                    }
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .padding(.leading, indentation + SidebarBranch.rowInset)
                    .padding(.trailing, branch.children.isEmpty ? SidebarBranch.rowInset : SidebarBranch.disclosureWidth)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityLabel(branch.tag.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(branch.tag.label)
                .contextMenu {
                    Group {
                        Button { model.tagWithOpenIcons = branch.tag } label: { Lucide.label("Change Tag Icon…", "shapes") }
                        IconColorMenu(icon: model.icon(for: branch.tag), selected: iconColor, palette: palette) { color in
                            model.setColor(color, for: branch.tag)
                        }
                    }
                    .disabled(!model.canOrganize)
                }

                if !branch.children.isEmpty {
                    DisclosureButton(name: branch.tag.label, palette: palette, isExpanded: $isExpanded)
                }
            }
            .id(branch.tag)
            if isExpanded && !branch.children.isEmpty {
                VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
                    ForEach(branch.children) { child in
                        TagBranchRow(branch: child, model: model, palette: palette, indentation: indentation + SidebarBranch.childIndent,
                                     reveal: reveal)
                    }
                }
                .transition(.opacity)
            }
        }
        .onChange(of: model.tagSelectionRequest, initial: true) { _, request in
            guard case .tag(let tag) = model.scope else { return }
            if selected {
                reveal(branch.tag)
            } else if !isExpanded && branch.tag.includes(tag) {
                withAnimation(reduceMotion ? nil : LibraryLayout.branchAnimation, completionCriteria: .removed) {
                    isExpanded = true
                } completion: {
                    guard model.tagSelectionRequest == request, model.isOpen(.tag(tag)) else { return }
                    reveal(tag)
                }
            }
        }
    }
}
