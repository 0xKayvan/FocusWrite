import SwiftUI

struct NoteBrowserSections: View {
    let store: NotesStore
    let palette: EditorPalette
    let browse: (NoteScope) -> Void
    let selectNewFolder: (UUID) -> Void

    @State private var showsTags = true
    @State private var folderEditor: FolderEditorRequest?
    @State private var folderToRemove: NoteFolder?

    private struct FolderEditorRequest: Identifiable {
        let id = UUID()
        var folder: NoteFolder?
        var parent: NoteFolder?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            scopeButton("All Notes", icon: "tray", scope: .all)
            scopeButton("Unfiled", icon: "tray.and.arrow.down", scope: .unfiled)

            let folders = Dictionary(grouping: store.folders, by: \.parentID)
            ForEach(folders[nil, default: []]) { folder in
                FolderBranchRow(folder: folder, folders: folders, selection: store.scope, palette: palette, browse: browse) { folder in
                    folderEditor = FolderEditorRequest(parent: folder)
                } rename: { folder in
                    folderEditor = FolderEditorRequest(folder: folder)
                } remove: { folder in
                    folderToRemove = folder
                }
            }
            Button { folderEditor = FolderEditorRequest() } label: {
                Label("New Folder", systemImage: "folder.badge.plus")
                    .font(.subheadline)
                    .foregroundStyle(palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SurfaceButtonStyle(palette: palette))
            .disabled(store.organizationLoadError != nil)

            let branches = store.tagTree
            if !branches.isEmpty {
                Rectangle().fill(palette.rule).frame(height: 1)
                    .padding(.vertical, 6)
                disclosure("Tags", isExpanded: $showsTags)
                if showsTags {
                    ForEach(branches) { branch in
                        TagBranchRow(branch: branch, selection: store.scope, palette: palette, browse: browse)
                    }
                }
            }

            Rectangle().fill(palette.rule).frame(height: 1)
                .padding(.vertical, 6)
            scopeButton("Archive", icon: "archivebox", scope: .archive)
            scopeButton("Trash", icon: "trash", scope: .trash)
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

    private func scopeButton(_ title: String, icon: String, scope: NoteScope) -> some View {
        let selected = store.scope == scope
        return Button {
            browse(scope)
        } label: {
            Label {
                Text(title).lineLimit(1)
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(selected ? palette.accent : palette.secondary)
            }
            .font(.subheadline)
            .fontWeight(selected ? .semibold : .regular)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }

    private func disclosure(_ title: String, isExpanded: Binding<Bool>) -> some View {
        Button {
            isExpanded.wrappedValue.toggle()
        } label: {
            Label(title, systemImage: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.secondary)
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded.wrappedValue ? "Expanded" : "Collapsed")
    }
}

private struct FolderBranchRow: View {
    let folder: NoteFolder
    let folders: [UUID?: [NoteFolder]]
    let selection: NoteScope
    let palette: EditorPalette
    let browse: (NoteScope) -> Void
    let create: (NoteFolder) -> Void
    let rename: (NoteFolder) -> Void
    let remove: (NoteFolder) -> Void
    @State private var isExpanded = true

    private var selected: Bool { selection == .folder(folder.id) }

    var body: some View {
        let children = folders[folder.id, default: []]
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                if !children.isEmpty {
                    Button { isExpanded.toggle() } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.secondary)
                            .frame(width: 19, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .accessibilityLabel(isExpanded ? "Collapse \(folder.name)" : "Expand \(folder.name)")
                }

                Button { browse(.folder(folder.id)) } label: {
                    Label {
                        Text(folder.name).lineLimit(1)
                    } icon: {
                        Image(systemName: "folder")
                            .foregroundStyle(selected ? palette.accent : palette.secondary)
                    }
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(folder.name)
                .contextMenu {
                    Group {
                        Button("New Subfolder…", systemImage: "folder.badge.plus") {
                            isExpanded = true
                            create(folder)
                        }
                        Button("Rename Folder…", systemImage: "pencil") { rename(folder) }
                        Button("Remove Folder…", systemImage: "trash", role: .destructive) { remove(folder) }
                    }
                    .labelStyle(.titleAndIcon)
                }
            }
            if isExpanded {
                ForEach(children) { child in
                    FolderBranchRow(folder: child, folders: folders, selection: selection, palette: palette,
                                    browse: browse, create: create, rename: rename, remove: remove)
                }
                .padding(.leading, 14)
            }
        }
    }
}

private struct TagBranchRow: View {
    let branch: NoteTagBranch
    let selection: NoteScope
    let palette: EditorPalette
    let browse: (NoteScope) -> Void
    @State private var isExpanded = true

    private var selected: Bool { selection == .tag(branch.tag) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                if branch.children.isEmpty {
                    Spacer().frame(width: 20)
                } else {
                    Button {
                        isExpanded.toggle()
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.secondary)
                            .frame(width: 20, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .accessibilityLabel(isExpanded ? "Collapse \(branch.tag.label)" : "Expand \(branch.tag.label)")
                }

                Button {
                    browse(.tag(branch.tag))
                } label: {
                    Text("#" + branch.tag.name)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? palette.accent : palette.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .padding(.horizontal, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityLabel(branch.tag.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(branch.tag.label)
            }
            if isExpanded {
                ForEach(branch.children) { child in
                    TagBranchRow(branch: child, selection: selection, palette: palette, browse: browse)
                }
                .padding(.leading, 14)
            }
        }
    }
}

struct FolderNameEditor: View {
    let folder: NoteFolder?
    var parent: NoteFolder?
    let palette: EditorPalette
    let save: (String) throws -> Void

    @State private var name = ""
    @State private var error: String?
    @FocusState private var focusesName: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(folder != nil ? "Rename Folder" : parent == nil ? "New Folder" : "New Subfolder")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let parent {
                Label(parent.name, systemImage: "folder")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondary)
            }
            TextField("Folder Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($focusesName)
                .onSubmit(confirm)
            if let error {
                Text(error).font(.subheadline).foregroundStyle(palette.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(folder == nil ? "Create" : "Save", action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 350)
        #else
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .presentationDetents([.medium])
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .background(palette.paper)
        .onAppear {
            name = folder?.name ?? ""
            focusesName = true
        }
    }

    private func confirm() {
        do {
            try save(name)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
