import SwiftUI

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
