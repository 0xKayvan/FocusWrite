import SwiftUI

struct LibraryView<Settings: View>: View {
    let store: NotesStore
    let palette: EditorPalette
    let browse: (NoteScope) -> Void
    let selectNewFolder: (UUID) -> Void
    @ViewBuilder let settings: () -> Settings

    @State private var tagIconCandidate: NoteTag?
    @State private var folderEditor: FolderEditorRequest?
    @State private var folderToRemove: NoteFolder?
    @Environment(\.colorScheme) private var colorScheme

    private struct FolderEditorRequest: Identifiable {
        let id = UUID()
        var folder: NoteFolder?
        var parent: NoteFolder?
    }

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

            let branches = store.tagTree
            if !branches.isEmpty {
                sectionRule
                VStack(alignment: .leading, spacing: LibraryLayout.rowSpacing) {
                    sectionHeading("Tags")
                    ForEach(branches) { branch in
                        TagBranchRow(branch: branch, store: store, palette: palette, browse: browse, reveal: revealTag) { tag in
                            tagIconCandidate = tag
                        }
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
                Button { folderEditor = FolderEditorRequest() } label: {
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
                .disabled(store.organizationLoadError != nil)
                .help("New Folder")
                .accessibilityLabel("New Folder")
            }
            scopeButton("Unfiled", icon: "inbox", scope: .unfiled)
                .modifier(FolderNoteDrop(store: store, folderID: nil, palette: palette))

            let folders = Dictionary(grouping: store.folders, by: \.parentID)
            ForEach(folders[nil, default: []]) { folder in
                FolderBranchRow(folder: folder, folders: folders, store: store, palette: palette, browse: browse) { folder in
                    folderEditor = FolderEditorRequest(parent: folder)
                } rename: { folder in
                    folderEditor = FolderEditorRequest(folder: folder)
                } remove: { folder in
                    folderToRemove = folder
                }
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
        .sheet(item: $tagIconCandidate) { tag in
            TagIconPicker(tag: tag, selected: store.customTagIcon(for: tag), palette: palette) { icon in
                store.setTagIcon(icon, for: tag)
            }
            .preferredColorScheme(colorScheme)
        }
        .sheet(item: $folderEditor) { request in
            FolderNameEditor(folder: request.folder, parent: request.parent, palette: palette) { name in
                if let folder = request.folder {
                    try store.renameFolder(folder.id, to: name)
                } else {
                    let id = try store.createFolder(named: name, in: request.parent?.id)
                    selectNewFolder(id)
                }
            }
            .preferredColorScheme(colorScheme)
        }
        .alert("Remove Folder?", isPresented: Binding(
            get: { folderToRemove != nil },
            set: { if !$0 { folderToRemove = nil } }
        ), presenting: folderToRemove) { folder in
            Button("Remove Folder", role: .destructive) { store.deleteFolder(folder.id) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            if store.folders.contains(where: { $0.parentID == folder.id }) {
                Text("\(folder.name) and its subfolders will be removed. Their notes will move to Unfiled.")
            } else {
                Text("Notes in \(folder.name) will move to Unfiled.")
            }
        }
    }

    private func scopeButton(_ title: String, icon: String, color: SidebarIconColor? = nil, scope: NoteScope) -> some View {
        let selected = store.scope == scope
        return Button {
            browse(scope)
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
