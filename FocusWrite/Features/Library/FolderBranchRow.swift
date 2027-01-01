import SwiftUI

struct FolderBranchRow: View {
    let folder: NoteFolder
    let folders: [UUID?: [NoteFolder]]
    let model: LibraryViewModel
    let palette: EditorPalette
    var indentation: CGFloat = 0
    @State private var isExpanded = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selected: Bool { model.isOpen(.folder(folder.id)) }

    var body: some View {
        let children = folders[folder.id, default: []]
        VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
            ZStack(alignment: .trailing) {
                Button { model.browse(.folder(folder.id)) } label: {
                    Label {
                        Text(folder.name).lineLimit(1)
                    } icon: {
                        Lucide.image(selected ? "folder-open" : "folder")
                            .foregroundStyle(folder.iconColor.map { Color(palette.iconColor($0)) }
                                             ?? (selected ? palette.accent : palette.secondary))
                    }
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .padding(.leading, indentation + SidebarBranch.rowInset)
                    .padding(.trailing, children.isEmpty ? SidebarBranch.rowInset : SidebarBranch.disclosureWidth)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(folder.name)
                .contextMenu {
                    Group {
                        Button {
                            withAnimation(reduceMotion ? nil : LibraryLayout.branchAnimation) { isExpanded = true }
                            model.createFolder(in: folder)
                        } label: {
                            Lucide.label("New Subfolder…", "folder-plus")
                        }
                        Button { model.rename(folder) } label: { Lucide.label("Rename Folder…", "pencil") }
                        IconColorMenu(icon: "folder", selected: folder.iconColor, palette: palette) { color in
                            model.setColor(color, for: folder)
                        }
                        .disabled(!model.canOrganize)
                        Button(role: .destructive) { model.folderToRemove = folder } label: { Lucide.label("Remove Folder…", "trash") }
                    }
                    .labelStyle(.titleAndIcon)
                }

                if !children.isEmpty {
                    DisclosureButton(name: folder.name, palette: palette, isExpanded: $isExpanded)
                }
            }
            .modifier(FolderNoteDrop(model: model, folderID: folder.id, palette: palette))
            if isExpanded && !children.isEmpty {
                VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
                    ForEach(children) { child in
                        FolderBranchRow(folder: child, folders: folders, model: model, palette: palette,
                                        indentation: indentation + SidebarBranch.childIndent)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}
