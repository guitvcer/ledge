import Foundation

/// The short text shown for a due date: "Today", "Friday", "12 Dec".
public struct DueLabel: Equatable, Sendable {
    public let text: String
    public let isOverdue: Bool
    public let isToday: Bool

    public init(due: DayDate, today: DayDate, strings: Strings, calendar: Calendar = .current) {
        let distance = due.days(since: today, calendar: calendar)
        isOverdue = distance < 0
        isToday = distance == 0
        switch distance {
        case -1: text = strings.yesterday
        case 0: text = strings.today
        case 1: text = strings.tomorrow
        case 2...6: text = DueLabel.format(due, "EEEE", strings, calendar).capitalizedFirst
        default:
            text = DueLabel.format(due, due.year == today.year ? "dMMM" : "dMMMyyyy", strings, calendar)
        }
    }

    private static func format(_ day: DayDate, _ template: String, _ strings: Strings, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = strings.language.locale
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: day.date(in: calendar))
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
