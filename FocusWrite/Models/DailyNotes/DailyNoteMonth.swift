import Foundation

/// A month laid out as a calendar page.
struct DailyNoteMonth: Equatable {
    private let first: DailyNoteDay

    init(containing day: DailyNoteDay) {
        first = day.adding(days: 1 - day.dayNumber)
    }

    var title: String { first.monthTitle }

    func adding(_ months: Int) -> Self {
        guard let date = first.date,
              let moved = DailyNoteDay.calendar(.current).date(byAdding: .month, value: months, to: date) else { return self }
        return Self(containing: DailyNoteDay(moved))
    }

    /// Six weeks of days, with `nil` outside the month, so every month has the same height.
    func cells(firstWeekday: Int = Calendar.current.firstWeekday) -> [DailyNoteDay?] {
        let calendar = DailyNoteDay.calendar(.current)
        guard let date = first.date, let count = calendar.range(of: .day, in: .month, for: date)?.count else { return [] }
        let leading = (calendar.component(.weekday, from: date) - firstWeekday + 7) % 7
        return (0..<42).map { index in
            let offset = index - leading
            return (0..<count).contains(offset) ? first.adding(days: offset) : nil
        }
    }

    static func weekdaySymbols(firstWeekday: Int = Calendar.current.firstWeekday) -> [String] {
        let symbols = Calendar.current.shortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(firstWeekday - 1 + $0) % 7] }
    }
}
