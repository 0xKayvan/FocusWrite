import SwiftUI

private let branchAnimation = Animation.easeInOut(duration: 0.22)
private let sidebarRowSpacing: CGFloat = 1

struct NoteBrowserSections<Settings: View>: View {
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
            VStack(spacing: sidebarRowSpacing) {
                scopeButton("All Notes", icon: "notebook-text", scope: .all)
                scopeButton("Daily Notes", icon: "calendar-days", scope: .daily)
                scopeButton("Archive", icon: "archive", scope: .archive)
                scopeButton("Trash", icon: "trash", scope: .trash)
            }

            sectionRule
            folderSection

            let branches = store.tagTree
            if !branches.isEmpty {
                sectionRule
                VStack(alignment: .leading, spacing: sidebarRowSpacing) {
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
        VStack(alignment: .leading, spacing: sidebarRowSpacing) {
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
            scopeButton("Unfiled", icon: "inbox", scope: .unfiled,
                        leadingInset: FolderBranchRow.disclosureWidth + FolderBranchRow.labelInset)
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
        .background(palette.sidebar)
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

    private func scopeButton(_ title: String, icon: String, scope: NoteScope, leadingInset: CGFloat = 8) -> some View {
        let selected = store.scope == scope
        return Button {
            browse(scope)
        } label: {
            Label {
                Text(title).lineLimit(1)
            } icon: {
                Lucide.image(icon)
                    .foregroundStyle(selected ? palette.accent : palette.secondary)
            }
            .font(.subheadline)
            .fontWeight(selected ? .semibold : .regular)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(.leading, leadingInset)
            .padding(.trailing, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }
}

private struct FolderNoteDrop: ViewModifier {
    let store: NotesStore
    let folderID: UUID?
    let palette: EditorPalette
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .dropDestination(for: DraggedNote.self) { notes, _ in
                var moved = false
                for note in notes {
                    if store.moveNote(note.id, to: folderID) { moved = true }
                }
                return moved
            } isTargeted: {
                isTargeted = $0 && store.organizationLoadError == nil
            }
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(palette.accent, lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct FolderBranchRow: View {
    static let disclosureWidth: CGFloat = 19
    static let labelInset: CGFloat = 3
    private static let childIndent: CGFloat = 10

    let folder: NoteFolder
    let folders: [UUID?: [NoteFolder]]
    let store: NotesStore
    let palette: EditorPalette
    var indentation: CGFloat = 0
    let browse: (NoteScope) -> Void
    let create: (NoteFolder) -> Void
    let rename: (NoteFolder) -> Void
    let remove: (NoteFolder) -> Void
    @State private var isExpanded = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selected: Bool { store.scope == .folder(folder.id) }

    var body: some View {
        let children = folders[folder.id, default: []]
        VStack(alignment: .leading, spacing: sidebarRowSpacing) {
            ZStack(alignment: .leading) {
                Button { browse(.folder(folder.id)) } label: {
                    Label {
                        Text(folder.name).lineLimit(1)
                    } icon: {
                        Lucide.image(selected ? "folder-open" : "folder")
                            .foregroundStyle(selected ? palette.accent : palette.secondary)
                    }
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .padding(.leading, indentation + Self.disclosureWidth + Self.labelInset)
                    .padding(.trailing, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(folder.name)
                .contextMenu {
                    Group {
                        Button {
                            withAnimation(reduceMotion ? nil : branchAnimation) { isExpanded = true }
                            create(folder)
                        } label: {
                            Lucide.label("New Subfolder…", "folder-plus")
                        }
                        Button { rename(folder) } label: { Lucide.label("Rename Folder…", "pencil") }
                        Button(role: .destructive) { remove(folder) } label: { Lucide.label("Remove Folder…", "trash") }
                    }
                    .labelStyle(.titleAndIcon)
                }

                if !children.isEmpty {
                    Button {
                        withAnimation(reduceMotion ? nil : branchAnimation) { isExpanded.toggle() }
                    } label: {
                        Lucide.image("chevron-right", size: 12)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .foregroundStyle(palette.secondary)
                            .frame(width: Self.disclosureWidth, height: 28, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .accessibilityLabel(isExpanded ? "Collapse \(folder.name)" : "Expand \(folder.name)")
                    .padding(.leading, indentation)
                }
            }
            .modifier(FolderNoteDrop(store: store, folderID: folder.id, palette: palette))
            if isExpanded && !children.isEmpty {
                VStack(alignment: .leading, spacing: sidebarRowSpacing) {
                    ForEach(children) { child in
                        FolderBranchRow(folder: child, folders: folders, store: store, palette: palette,
                                        indentation: indentation + Self.childIndent,
                                        browse: browse, create: create, rename: rename, remove: remove)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}

private struct TagBranchRow: View {
    private static let disclosureWidth: CGFloat = 20
    private static let labelInset: CGFloat = 5
    private static let childIndent: CGFloat = 14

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

    var body: some View {
        VStack(alignment: .leading, spacing: sidebarRowSpacing) {
            ZStack(alignment: .leading) {
                Button {
                    browse(.tag(branch.tag))
                } label: {
                    Lucide.label(branch.tag.name, store.tagIcon(for: branch.tag))
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? palette.accent : palette.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .padding(.leading, indentation + Self.disclosureWidth + Self.labelInset)
                        .padding(.trailing, Self.labelInset)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: selected))
                .accessibilityLabel(branch.tag.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(branch.tag.label)
                .contextMenu {
                    Button { editIcon(branch.tag) } label: { Lucide.label("Change Tag Icon…", "shapes") }
                        .disabled(store.organizationLoadError != nil)
                }

                if !branch.children.isEmpty {
                    Button {
                        withAnimation(reduceMotion ? nil : branchAnimation) { isExpanded.toggle() }
                    } label: {
                        Lucide.image("chevron-right", size: 12)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .foregroundStyle(palette.secondary)
                            .frame(width: Self.disclosureWidth, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(palette: palette))
                    .accessibilityLabel(isExpanded ? "Collapse \(branch.tag.label)" : "Expand \(branch.tag.label)")
                    .padding(.leading, indentation)
                }
            }
            .id(branch.tag)
            if isExpanded && !branch.children.isEmpty {
                VStack(alignment: .leading, spacing: sidebarRowSpacing) {
                    ForEach(branch.children) { child in
                        TagBranchRow(branch: child, store: store, palette: palette, indentation: indentation + Self.childIndent,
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
                withAnimation(reduceMotion ? nil : branchAnimation, completionCriteria: .removed) {
                    isExpanded = true
                } completion: {
                    guard store.tagSelectionRequest == request, store.scope == .tag(tag) else { return }
                    reveal(tag)
                }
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
                Lucide.label(parent.name, "folder")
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
