import Foundation

/// Payday Super rules (in force from 1 July 2026).
enum SuperRules {
    /// Super Guarantee rate from 1 July 2025.
    static let guaranteeRate: Decimal = 0.12

    /// Super must reach the fund within this many business days after payday.
    static let dueBusinessDays = 7

    /// First contribution for a new employee gets a longer window.
    static let newEmployeeDueBusinessDays = 20

    /// Payday Super start date. Pays before this were on the old quarterly system.
    static let startDate: Date = {
        BusinessDays.appCalendar.date(from: DateComponents(year: 2026, month: 7, day: 1))!
    }()

    /// Payslip amounts are rounded, so a gap under this is not treated as a shortfall.
    static let tolerance: Decimal = 0.05

    static func expectedSuper(ordinaryEarnings: Decimal) -> Decimal {
        roundCents(ordinaryEarnings * guaranteeRate)
    }

    /// Positive when the payslip shows less super than 12% of ordinary earnings.
    static func shortfall(ordinaryEarnings: Decimal?, superOnSlip: Decimal) -> Decimal? {
        guard let ordinaryEarnings, ordinaryEarnings > 0 else { return nil }
        let gap = expectedSuper(ordinaryEarnings: ordinaryEarnings) - superOnSlip
        return gap > tolerance ? roundCents(gap) : nil
    }

    static func dueDate(payday: Date, isFirstPay: Bool, businessDays: BusinessDays = BusinessDays()) -> Date {
        businessDays.adding(isFirstPay ? newEmployeeDueBusinessDays : dueBusinessDays, to: payday)
    }

    /// Start of the Australian financial year (1 July) containing `date`.
    static func financialYearStart(for date: Date, calendar: Calendar = BusinessDays.appCalendar) -> Date {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let startYear = month >= 7 ? year : year - 1
        return calendar.date(from: DateComponents(year: startYear, month: 7, day: 1))!
    }

    static func roundCents(_ value: Decimal) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, 2, .plain)
        return result
    }
}
