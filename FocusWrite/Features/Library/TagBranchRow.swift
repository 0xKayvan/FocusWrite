import SwiftUI

struct TagBranchRow: View {
    let branch: NoteTagBranch
    let store: NotesStore
    let palette: EditorPalette
    var indentation: CGFloat = 0
    let browse: (NoteScope) -> Void
    let reveal: (NoteTag) -> Void
    let editIcon: (NoteTag) -> Void
    @State private var isExpanded = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selected: Bool { store.scope == .tag(branch.tag) }
    private var iconColor: SidebarIconColor? { store.iconColor(for: branch.tag) }

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
            ZStack(alignment: .trailing) {
                Button {
                    browse(.tag(branch.tag))
                } label: {
                    Label {
                        Text(branch.tag.name)
                    } icon: {
                        Lucide.image(store.tagIcon(for: branch.tag))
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
                        Button { editIcon(branch.tag) } label: { Lucide.label("Change Tag Icon…", "shapes") }
                        IconColorMenu(icon: store.tagIcon(for: branch.tag), selected: iconColor, palette: palette) { color in
                            store.setIconColor(color, for: branch.tag)
                        }
                    }
                    .disabled(store.organizationLoadError != nil)
                }

                if !branch.children.isEmpty {
                    DisclosureButton(name: branch.tag.label, palette: palette, isExpanded: $isExpanded)
                }
            }
            .id(branch.tag)
            if isExpanded && !branch.children.isEmpty {
                VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
                    ForEach(branch.children) { child in
                        TagBranchRow(branch: child, store: store, palette: palette, indentation: indentation + SidebarBranch.childIndent,
                                     browse: browse, reveal: reveal, editIcon: editIcon)
                    }
                }
                .transition(.opacity)
            }
        }
        .onChange(of: store.tagSelectionRequest, initial: true) { _, request in
            guard case .tag(let tag) = store.scope else { return }
            if selected {
                reveal(branch.tag)
            } else if !isExpanded && branch.tag.includes(tag) {
                withAnimation(reduceMotion ? nil : LibraryLayout.branchAnimation, completionCriteria: .removed) {
                    isExpanded = true
                } completion: {
                    guard store.tagSelectionRequest == request, store.scope == .tag(tag) else { return }
                    reveal(tag)
                }
            }
        }
    }
}
