import Foundation

/// How the date is written in the title of a daily note.
enum DailyNoteDateFormat: String, CaseIterable, Identifiable {
    case system = "System"
    case systemWeekday = "System with Weekday"
    case dayMonthNameYear = "DD MMMM YYYY"
    case dayShortMonthYear = "DD MMM YYYY"
    case monthNameDayYear = "MMMM D, YYYY"
    case dayMonthYear = "DD MM YYYY"
    case dayMonthYearDashes = "DD-MM-YYYY"
    case dayMonthYearDots = "DD.MM.YYYY"
    case dayMonthYearSlashes = "DD/MM/YYYY"
    case monthDayYearSlashes = "MM/DD/YYYY"
    case yearMonthDay = "YYYY-MM-DD"

    static let defaultsKey = "dailyNoteDateFormat"

    var id: Self { self }

    static func saved(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    func string(from date: Date, locale: Locale = .autoupdatingCurrent) -> String {
        switch self {
        case .system: date.formatted(.dateTime.month(.wide).day().year().locale(locale))
        case .systemWeekday: date.formatted(.dateTime.weekday(.wide).month(.wide).day().year().locale(locale))
        case .dayMonthNameYear: verbatim("\(day: .twoDigits) \(month: .wide) \(year: .padded(4))", date, locale)
        case .dayShortMonthYear: verbatim("\(day: .twoDigits) \(month: .abbreviated) \(year: .padded(4))", date, locale)
        case .monthNameDayYear: verbatim("\(month: .wide) \(day: .defaultDigits), \(year: .padded(4))", date, locale)
        case .dayMonthYear: verbatim("\(day: .twoDigits) \(month: .twoDigits) \(year: .padded(4))", date, locale)
        case .dayMonthYearDashes: verbatim("\(day: .twoDigits)-\(month: .twoDigits)-\(year: .padded(4))", date, locale)
        case .dayMonthYearDots: verbatim("\(day: .twoDigits).\(month: .twoDigits).\(year: .padded(4))", date, locale)
        case .dayMonthYearSlashes: verbatim("\(day: .twoDigits)/\(month: .twoDigits)/\(year: .padded(4))", date, locale)
        case .monthDayYearSlashes: verbatim("\(month: .twoDigits)/\(day: .twoDigits)/\(year: .padded(4))", date, locale)
        case .yearMonthDay:
            verbatim("\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)", date, Locale(identifier: "en_US_POSIX"))
        }
    }

    /// Today’s date in this format. The system format is named because it can match another one.
    func example(for date: Date = .now) -> String {
        self == .system ? "\(string(from: date)) (System)" : string(from: date)
    }

    private func verbatim(_ format: Date.FormatString, _ date: Date, _ locale: Locale) -> String {
        date.formatted(Date.VerbatimFormatStyle(
            format: format, locale: locale, timeZone: .current, calendar: Calendar(identifier: .gregorian)
        ))
    }
}
