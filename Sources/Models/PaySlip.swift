import Foundation
import SwiftData

@Model
final class PaySlip {
    var id: UUID = UUID()
    var employer: String = ""
    var payday: Date = Date()
    /// Ordinary time earnings for this pay (usually base pay, not overtime). Optional.
    var ordinaryEarnings: Decimal?
    var superOnSlip: Decimal = 0
    var isFirstPayWithEmployer: Bool = false
    var receivedOn: Date?
    var markedMissingOn: Date?
    /// Demo payslips from "Try with sample payslips". They don't count toward the free limit.
    var isSample: Bool = false
    @Attribute(.externalStorage) var imageData: Data?
    var createdAt: Date = Date()

    init(
        employer: String,
        payday: Date,
        ordinaryEarnings: Decimal?,
        superOnSlip: Decimal,
        isFirstPayWithEmployer: Bool,
        imageData: Data? = nil
    ) {
        self.employer = employer
        self.payday = payday
        self.ordinaryEarnings = ordinaryEarnings
        self.superOnSlip = superOnSlip
        self.isFirstPayWithEmployer = isFirstPayWithEmployer
        self.imageData = imageData
    }

    var dueDate: Date {
        SuperRules.dueDate(payday: payday, isFirstPay: isFirstPayWithEmployer)
    }

    var shortfall: Decimal? {
        SuperRules.shortfall(ordinaryEarnings: ordinaryEarnings, superOnSlip: superOnSlip)
    }

    func status(now: Date = .now) -> Status {
        if receivedOn != nil { return .received }
        if markedMissingOn != nil { return .missing }
        let calendar = BusinessDays.appCalendar
        return calendar.startOfDay(for: now) > dueDate ? .checkNow : .waiting
    }

    enum Status: String, CaseIterable {
        case missing, checkNow, waiting, received

        var title: String {
            switch self {
            case .missing: "Not received"
            case .checkNow: "Check your fund"
            case .waiting: "Waiting"
            case .received: "Received"
            }
        }

        var symbol: String {
            switch self {
            case .missing: "exclamationmark.triangle.fill"
            case .checkNow: "bell.badge.fill"
            case .waiting: "clock"
            case .received: "checkmark.circle.fill"
            }
        }
    }
}
