import Foundation
import StoreKit
import Observation

/// Whether the user has Payday Check Pro, and what the free plan allows.
///
/// The App Store is the source of truth: `subscriptionStatusTask` on the root view
/// feeds every status change into `update(from:)`. Nothing is stored locally, so a
/// refund or expiry takes effect the next time the app sees the status.
@Observable
@MainActor
final class ProAccess {
    /// Subscription group ID. The value here matches PaydayCheck.storekit for local testing;
    /// replace it with the group ID App Store Connect shows before release.
    nonisolated static let groupID = "21500001"
    nonisolated static let productIDs = ["app.paydaycheck.pro.yearly", "app.paydaycheck.pro.monthly"]

    /// Real (non-sample) payslips a free user can keep.
    nonisolated static let freeLimit = 3

    private(set) var isPro = false
    private(set) var hasLoadedStatus = false

    func update(from statuses: [Product.SubscriptionInfo.Status]) {
        let verifiedStates = statuses.compactMap { status -> Product.SubscriptionInfo.RenewalState? in
            guard case .verified = status.transaction else { return nil }
            return status.state
        }
        isPro = Self.grantsAccess(verifiedStates)
        hasLoadedStatus = true
    }

    func markStatusUnavailable() {
        hasLoadedStatus = true
    }

    #if DEBUG
    /// Screenshot mode only: hides the free-plan banner.
    func enableForScreenshots() {
        isPro = true
        hasLoadedStatus = true
    }
    #endif

    /// Billing retry and grace period keep access so a failed card doesn't lock someone out mid-month.
    nonisolated static func grantsAccess(_ states: [Product.SubscriptionInfo.RenewalState]) -> Bool {
        states.contains { [.subscribed, .inGracePeriod, .inBillingRetryPeriod].contains($0) }
    }

    nonisolated static func canAdd(realPayslipCount: Int, isPro: Bool) -> Bool {
        isPro || realPayslipCount < freeLimit
    }

    func canAdd(realPayslipCount: Int) -> Bool {
        Self.canAdd(realPayslipCount: realPayslipCount, isPro: isPro)
    }

    /// Finishes transactions that arrive outside the paywall (renewals, Ask to Buy approvals,
    /// purchases made on another device). Status changes still reach `update(from:)`.
    nonisolated static func listenForTransactions() -> Task<Void, Never> {
        Task.detached {
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
            }
        }
    }
}

enum AppLinks {
    /// Apple's standard licence agreement, used unless you publish your own terms.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    /// TODO before App Store submission: host a privacy policy and put its URL here.
    /// Apple requires a working privacy policy link for apps with subscriptions.
    static let privacyPolicy: URL? = nil
}
