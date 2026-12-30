import SwiftUI

struct DailyNoteDateEditor: View {
    let store: NotesStore
    let note: Note
    let palette: EditorPalette

    @State private var date: Date
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(store: NotesStore, note: Note, palette: EditorPalette) {
        self.store = store
        self.note = note
        self.palette = palette
        _date = State(initialValue: store.dailyNoteDay(for: note.id)?.date ?? .now)
    }

    private var day: DailyNoteDay { DailyNoteDay(date) }
    private var isTaken: Bool { store.dailyNoteID(for: day).map { $0 != note.id } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Change Date").font(.headline).accessibilityAddTraits(.isHeader)
            Text(note.title)
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
                .lineLimit(1)

            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .frame(maxWidth: .infinity)

            Text(error ?? (isTaken ? "This day already has a daily note." : day.title(in: store.dailyNoteDateFormat)))
                .font(.subheadline)
                .foregroundStyle(palette.secondary)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Change", action: finish)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isTaken || day == store.dailyNoteDay(for: note.id))
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 320)
        #else
        .frame(maxHeight: .infinity, alignment: .top)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .background(palette.paper)
        .onChange(of: date) { _, _ in error = nil }
    }

    private func finish() {
        do {
            try store.changeDailyNoteDay(of: note.id, to: day)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
