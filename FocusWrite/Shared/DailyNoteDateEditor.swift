import SwiftUI

struct DailyNoteDateEditor: View {
    let store: NotesStore
    let note: Note
    let palette: EditorPalette
    private let original: DailyNoteDay
    private let takenDays: Set<DailyNoteDay>

    @State private var day: DailyNoteDay
    @State private var month: DailyNoteMonth
    @State private var error: String?
    @FocusState private var focusesCalendar: Bool
    @Environment(\.dismiss) private var dismiss

    #if os(macOS)
    private let cellHeight: CGFloat = 36
    #else
    private let cellHeight: CGFloat = 44
    #endif

    init(store: NotesStore, note: Note, palette: EditorPalette) {
        self.store = store
        self.note = note
        self.palette = palette
        original = store.dailyNoteDay(for: note.id) ?? DailyNoteDay()
        takenDays = store.dailyNoteDays(excluding: note.id)
        _day = State(initialValue: original)
        _month = State(initialValue: DailyNoteMonth(containing: original))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Change Date").font(.headline).accessibilityAddTraits(.isHeader)
                Text(note.title)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
            }

            VStack(spacing: 6) {
                monthHeader
                calendar
            }

            Text(error ?? day.title(in: .systemWeekday))
                .font(.subheadline)
                .foregroundStyle(palette.secondary)

            HStack {
                Button("Today") { select(DailyNoteDay()) }
                    .disabled(takenDays.contains(DailyNoteDay()))
                    .help(takenDays.contains(DailyNoteDay()) ? "Today already has a daily note" : "Select Today")
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Change", action: finish)
                    .keyboardShortcut(.defaultAction)
                    .disabled(day == original)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 340)
        #else
        .frame(maxWidth: 420, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        #endif
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .background(palette.paper)
        .onAppear { focusesCalendar = true }
    }

    private var monthHeader: some View {
        HStack(spacing: 2) {
            Text(month.title)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            monthButton("Previous Month", icon: "chevron-left", offset: -1)
            monthButton("Next Month", icon: "chevron-right", offset: 1)
        }
        .padding(.leading, 6)
    }

    private func monthButton(_ title: String, icon: String, offset: Int) -> some View {
        Button { month = month.adding(offset) } label: {
            Lucide.image(icon)
                .frame(width: cellHeight, height: cellHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle(palette: palette))
        .help(title)
        .accessibilityLabel(title)
    }

    private var calendar: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(Array(DailyNoteMonth.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondary)
                    .frame(height: 24)
                    .accessibilityHidden(true)
            }
            ForEach(Array(month.cells().enumerated()), id: \.offset) { _, cell in
                if let cell { dayButton(cell) } else { Color.clear.frame(height: cellHeight) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focusesCalendar)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            switch press.key {
            case .leftArrow: moveSelection(by: -1)
            case .rightArrow: moveSelection(by: 1)
            case .upArrow: moveSelection(by: -7)
            default: moveSelection(by: 7)
            }
            return .handled
        }
    }

    private func dayButton(_ cell: DailyNoteDay) -> some View {
        let isSelected = cell == day
        let isToday = cell == DailyNoteDay()
        let isTaken = takenDays.contains(cell)
        return Button { select(cell) } label: {
            Text(cell.dayNumber, format: .number)
                .font(.system(size: 13, weight: isSelected || isToday ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isSelected ? palette.paper : isTaken ? palette.secondary.opacity(0.5) : isToday ? palette.accent : palette.ink)
                .frame(width: cellHeight, height: cellHeight)
                .background { if isSelected { Circle().fill(palette.accent) } }
                .overlay(alignment: .bottom) {
                    if isTaken {
                        Circle().fill(palette.secondary.opacity(0.7)).frame(width: 4, height: 4).padding(.bottom, 4)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isTaken)
        .help(isTaken ? "This day already has a daily note" : "")
        .accessibilityLabel(cell.title(in: .systemWeekday))
        .accessibilityValue(isTaken ? "Already has a daily note" : isToday ? "Today" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select(_ day: DailyNoteDay) {
        self.day = day
        month = DailyNoteMonth(containing: day)
        error = nil
    }

    /// Moves in steps of `offset`, passing over days that already have a note.
    private func moveSelection(by offset: Int) {
        var next = day.adding(days: offset)
        while takenDays.contains(next) { next = next.adding(days: offset) }
        select(next)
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
