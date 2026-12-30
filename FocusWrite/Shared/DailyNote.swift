import Foundation

/// A calendar day stored as `yyyy-MM-dd`, so a daily note keeps its day when the time zone changes.
struct DailyNoteDay: Hashable, Comparable, Codable {
    let key: String

    init(_ date: Date = .now, timeZone: TimeZone = .current) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        key = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    init(from decoder: Decoder) throws {
        key = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }

    static func < (left: Self, right: Self) -> Bool { left.key < right.key }

    /// Noon on this day, which exists in every time zone.
    var date: Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Self.calendar(.current).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    func title(in format: DailyNoteDateFormat) -> String {
        date.map { format.string(from: $0) } ?? key
    }

    func noteText(in format: DailyNoteDateFormat) -> String { "# \(title(in: format))\n\n" }

    /// Whether `title` is this day's date in any format, so notes keep their automatic title after the setting changes.
    func isAutomaticTitle(_ title: String) -> Bool {
        DailyNoteDateFormat.allCases.contains { self.title(in: $0) == title }
    }

    /// Updates the heading in `text` if it is still this day's date.
    func retitling(_ text: String, to day: Self, in format: DailyNoteDateFormat) -> String {
        let heading = text.prefix { !$0.isNewline }
        guard heading.hasPrefix("# "), isAutomaticTitle(String(heading.dropFirst(2))) else { return text }
        return "# \(day.title(in: format))" + text.dropFirst(heading.count)
    }

    var monthTitle: String {
        date?.formatted(.dateTime.month(.wide).year()) ?? key
    }

    /// “Today” or “Yesterday”, relative to `today`.
    func relativeTitle(to today: Self) -> String? {
        if self == today { return "Today" }
        guard let date = today.date, let yesterday = Self.calendar(.current).date(byAdding: .day, value: -1, to: date),
              self == Self(yesterday) else { return nil }
        return "Yesterday"
    }

    var dayNumber: Int { Int(key.suffix(2)) ?? 0 }

    func adding(days: Int) -> Self {
        date.flatMap { Self.calendar(.current).date(byAdding: .day, value: days, to: $0) }.map { Self($0) } ?? self
    }

    fileprivate static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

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
