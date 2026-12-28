import Foundation

/// A calendar day as "2026-12-27", the format the web app's files use. Days in this form sort correctly as text.
public typealias Day = String

public enum Days {
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = calendar.timeZone
        return c
    }

    public static func day(of date: Date, calendar: Calendar = .current) -> Day {
        let p = gregorian(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }

    public static func date(of day: Day, calendar: Calendar = .current) -> Date? {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return gregorian(calendar).date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    public static func adding(_ count: Int, to day: Day, calendar: Calendar = .current) -> Day {
        guard let date = date(of: day, calendar: calendar),
              let next = gregorian(calendar).date(byAdding: .day, value: count, to: date) else { return day }
        return Self.day(of: next, calendar: calendar)
    }

    /// The first day of the week that holds `day`, by the phone's own calendar.
    public static func weekStart(of day: Day, calendar: Calendar = .current) -> Day {
        guard let date = date(of: day, calendar: calendar),
              let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return day }
        return Self.day(of: week.start, calendar: calendar)
    }
}
