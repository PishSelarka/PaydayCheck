import Foundation

/// Counts business days the way Payday Super deadlines are counted:
/// weekends and Australia-wide public holidays are skipped.
///
/// State-only holidays (e.g. Melbourne Cup, King's Birthday dates that differ by state)
/// are not included, so a due date can be a day early in some states. That errs on the
/// side of reminding the user slightly early rather than late.
struct BusinessDays: Sendable {
    let calendar: Calendar

    init(calendar: Calendar = BusinessDays.appCalendar) {
        self.calendar = calendar
    }

    /// Gregorian calendar in the phone's own time zone, so due dates line up with the
    /// dates the user picks and sees (an Australian user's phone is on their state's time).
    static let appCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        cal.locale = Locale(identifier: "en_AU")
        return cal
    }()

    /// The date `count` business days after `start` (start day itself is not counted).
    func adding(_ count: Int, to start: Date) -> Date {
        var date = calendar.startOfDay(for: start)
        var remaining = count
        while remaining > 0 {
            date = calendar.date(byAdding: .day, value: 1, to: date)!
            if isBusinessDay(date) { remaining -= 1 }
        }
        return date
    }

    func isBusinessDay(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        if weekday == 1 || weekday == 7 { return false } // Sunday, Saturday
        return !isNationalPublicHoliday(date)
    }

    func isNationalPublicHoliday(_ date: Date) -> Bool {
        let year = calendar.component(.year, from: date)
        let day = calendar.startOfDay(for: date)
        return nationalHolidays(in: year).contains(day)
    }

    /// Holidays observed in every state and territory.
    func nationalHolidays(in year: Int) -> Set<Date> {
        var days: [Date] = []
        func make(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day))!
        }
        // New Year's Day and Australia Day move to Monday when they fall on a weekend.
        days.append(mondayIfWeekend(make(1, 1)))
        days.append(mondayIfWeekend(make(1, 26)))
        // Anzac Day is not moved in every state, so only the actual date is used.
        days.append(make(4, 25))

        let easter = easterSunday(year)
        days.append(calendar.date(byAdding: .day, value: -2, to: easter)!) // Good Friday
        days.append(calendar.date(byAdding: .day, value: 1, to: easter)!)  // Easter Monday

        // Christmas and Boxing Day, with substitute days when they fall on a weekend.
        let christmas = make(12, 25)
        let boxing = make(12, 26)
        switch calendar.component(.weekday, from: christmas) {
        case 7: // Saturday: Christmas → Mon 27, Boxing (Sun) → Tue 28
            days += [make(12, 27), make(12, 28)]
        case 1: // Sunday: Christmas → Tue 27, Boxing Day stays Mon 26
            days += [boxing, make(12, 27)]
        case 6: // Friday: Boxing Day is Saturday → Mon 28
            days += [christmas, make(12, 28)]
        default:
            days += [christmas, boxing]
        }
        return Set(days.map { calendar.startOfDay(for: $0) })
    }

    private func mondayIfWeekend(_ date: Date) -> Date {
        switch calendar.component(.weekday, from: date) {
        case 7: return calendar.date(byAdding: .day, value: 2, to: date)!
        case 1: return calendar.date(byAdding: .day, value: 1, to: date)!
        default: return date
        }
    }

    /// Anonymous Gregorian algorithm.
    func easterSunday(_ year: Int) -> Date {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}
