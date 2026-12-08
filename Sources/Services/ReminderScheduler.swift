import Foundation
import UserNotifications

/// Local notifications only: no server, no account.
@MainActor
enum ReminderScheduler {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Reminds the user the morning after the due date, when the money should be visible in the fund.
    static func schedule(for slip: PaySlip) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [slip.id.uuidString])
        guard slip.receivedOn == nil, slip.markedMissingOn == nil else { return }

        let calendar = BusinessDays.appCalendar
        let remindDay = BusinessDays().adding(1, to: slip.dueDate)
        var components = calendar.dateComponents([.year, .month, .day], from: remindDay)
        components.hour = 9
        components.timeZone = calendar.timeZone
        guard let fireDate = calendar.date(from: components), fireDate > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = "Has your super arrived?"
        content.body = "\(Money.format(slip.superOnSlip)) from \(slip.employer) was due in your fund by \(slip.dueDate.formatted(date: .abbreviated, time: .omitted)). Open your fund's app to check."
        content.sound = .default
        content.userInfo = ["slipID": slip.id.uuidString]

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: slip.id.uuidString, content: content, trigger: trigger))
    }

    static func cancel(for slip: PaySlip) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [slip.id.uuidString])
    }
}
