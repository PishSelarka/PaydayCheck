import Foundation
import SwiftData

/// Lets a new user (or App Review) see how the app works without a real payslip.
enum SampleData {
    @MainActor
    static func insert(into context: ModelContext, now: Date = .now) {
        let calendar = BusinessDays.appCalendar
        func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now)! }

        let received = PaySlip(employer: "Harbour Cafe", payday: daysAgo(28), ordinaryEarnings: 2000, superOnSlip: 240, isFirstPayWithEmployer: false)
        received.receivedOn = daysAgo(22)

        let overdue = PaySlip(employer: "Harbour Cafe", payday: daysAgo(14), ordinaryEarnings: 2000, superOnSlip: 240, isFirstPayWithEmployer: false)

        let underpaid = PaySlip(employer: "Harbour Cafe", payday: daysAgo(2), ordinaryEarnings: 2000, superOnSlip: 220, isFirstPayWithEmployer: false)

        for slip in [received, overdue, underpaid] {
            slip.isSample = true
            context.insert(slip)
        }
    }

    @MainActor
    static func remove(from context: ModelContext) {
        try? context.delete(model: PaySlip.self, where: #Predicate { $0.isSample })
    }
}
