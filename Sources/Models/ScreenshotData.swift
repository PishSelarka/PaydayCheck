#if DEBUG
import Foundation
import SwiftData

/// Demo data for App Store screenshots. Debug builds only: launch with `-demo`.
/// It goes into an in-memory store, so it never touches real payslips.
enum ScreenshotData {
    static let launchArgument = "-demo"

    static var isEnabled: Bool { ProcessInfo.processInfo.arguments.contains(launchArgument) }

    @MainActor
    static func insert(into context: ModelContext, now: Date = .now) {
        let calendar = BusinessDays.appCalendar
        func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now)! }

        func slip(_ employer: String, _ days: Int, ote: Decimal, superAmount: Decimal, receivedDaysAgo: Int? = nil) -> PaySlip {
            let s = PaySlip(employer: employer, payday: daysAgo(days), ordinaryEarnings: ote, superOnSlip: superAmount, isFirstPayWithEmployer: false)
            s.createdAt = daysAgo(days)
            if let r = receivedDaysAgo { s.receivedOn = daysAgo(r) }
            return s
        }

        let slips = [
            slip("Harbour Cafe", 28, ote: 2000, superAmount: 240, receivedDaysAgo: 21),
            slip("Northside Physio", 16, ote: 2600, superAmount: 312, receivedDaysAgo: 9),
            slip("Harbour Cafe", 14, ote: 2000, superAmount: 240),
            slip("Northside Physio", 2, ote: 2600, superAmount: 312),
            slip("Harbour Cafe", 2, ote: 2000, superAmount: 220),
        ]
        slips.forEach(context.insert)
    }
}
#endif
