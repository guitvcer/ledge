import Foundation

/// A calendar day without a time. Google Tasks stores due dates this way.
public struct DayDate: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Reads the day out of a timestamp such as `2026-12-01T00:00:00.000Z`.
    public init?(rfc3339 text: String) {
        let parts = text.prefix(10).split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
            (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var rfc3339: String {
        String(format: "%04d-%02d-%02dT00:00:00.000Z", year, month, day)
    }

    /// Noon of this day, so daylight-saving shifts never move it to a neighbour.
    public func date(in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    public func adding(days: Int, calendar: Calendar = .current) -> DayDate {
        let start = date(in: calendar)
        return DayDate(calendar.date(byAdding: .day, value: days, to: start) ?? start, calendar: calendar)
    }

    public func days(since other: DayDate, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: other.date(in: calendar), to: date(in: calendar)).day ?? 0
    }

    public static func < (left: DayDate, right: DayDate) -> Bool {
        (left.year, left.month, left.day) < (right.year, right.month, right.day)
    }
}
