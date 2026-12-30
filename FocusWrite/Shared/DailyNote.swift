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

    var title: String {
        date?.formatted(.dateTime.weekday(.wide).month(.wide).day().year()) ?? key
    }

    var noteText: String { "# \(title)\n\n" }

    /// Updates the heading in `text` if it is still this day's title.
    func retitling(_ text: String, to day: Self) -> String {
        let heading = "# \(title)"
        guard text.hasPrefix(heading) else { return text }
        let rest = text.dropFirst(heading.count)
        guard rest.first?.isNewline ?? true else { return text }
        return "# \(day.title)" + rest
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

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
