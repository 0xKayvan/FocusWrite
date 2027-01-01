import SwiftUI

struct LibraryView<Settings: View>: View {
    @Bindable var model: LibraryViewModel
    let palette: EditorPalette
    @ViewBuilder let settings: () -> Settings

    @Environment(\.colorScheme) private var colorScheme

    private func librarySections(revealTag: @escaping (NoteTag) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: LibraryLayout.rowSpacing) {
                scopeButton("All Notes", icon: "notebook-text", color: .blue, scope: .all)
                scopeButton("Daily Notes", icon: "calendar-days", color: .orange, scope: .daily)
                scopeButton("Archive", icon: "archive", color: .purple, scope: .archive)
                scopeButton("Trash", icon: "trash", color: .red, scope: .trash)
            }

            sectionRule
            folderSection

            let branches = model.tags
            if !branches.isEmpty {
                sectionRule
                VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
                    sectionHeading("Tags")
                    ForEach(branches) { branch in
                        TagBranchRow(branch: branch, model: model, palette: palette, reveal: revealTag)
                    }
                }
            }
        }
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
            HStack(spacing: 4) {
                sectionHeading("Folders")
                Spacer()
                Button { model.createFolder() } label: {
                    Lucide.image("folder-plus")
                        .foregroundStyle(palette.accent)
                        #if os(macOS)
                        .frame(width: 30, height: 28)
                        #else
                        .frame(width: 44, height: 44)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette))
                .disabled(!model.canOrganize)
                .help("New Folder")
                .accessibilityLabel("New Folder")
            }
            scopeButton("Unfiled", icon: "inbox", scope: .unfiled)
                .modifier(FolderNoteDrop(model: model, folderID: nil, palette: palette))

            let folders = model.folders
            ForEach(folders[nil, default: []]) { folder in
                FolderBranchRow(folder: folder, folders: folders, model: model, palette: palette)
            }
        }
    }

    private var sectionRule: some View {
        Rectangle().fill(palette.rule).frame(height: 1)
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.secondary.opacity(0.82))
            .padding(.horizontal, 8)
            .frame(minHeight: 24)
            .accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    librarySections { proxy.scrollTo($0) }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            sectionRule
            settings()
                .padding(8)
        }
        .sheet(item: $model.tagWithOpenIcons) { tag in
            TagIconPicker(tag: tag, selected: model.customIcon(for: tag), palette: palette) { icon in
                model.setIcon(icon, for: tag)
            }
            .preferredColorScheme(colorScheme)
        }
        .sheet(item: $model.folderEditor) { request in
            FolderNameEditor(folder: request.folder, parent: request.parent, palette: palette) { name in
                try model.saveFolder(named: name, for: request)
            }
            .preferredColorScheme(colorScheme)
        }
        .alert("Remove Folder?", isPresented: Binding(
            get: { model.folderToRemove != nil },
            set: { if !$0 { model.folderToRemove = nil } }
        ), presenting: model.folderToRemove) { folder in
            Button("Remove Folder", role: .destructive) { model.remove(folder) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            Text(model.removalMessage(for: folder))
        }
    }

    private func scopeButton(_ title: String, icon: String, color: SidebarIconColor? = nil, scope: NoteScope) -> some View {
        let selected = model.isOpen(scope)
        return Button {
            model.browse(scope)
        } label: {
            Label {
                Text(title).lineLimit(1)
            } icon: {
                Lucide.image(icon)
                    .foregroundStyle(color.map { Color(palette.iconColor($0)) }
                                     ?? (selected ? palette.accent : palette.secondary))
            }
            .font(.subheadline)
            .fontWeight(selected ? .semibold : .regular)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(.horizontal, SidebarBranch.rowInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }
}
