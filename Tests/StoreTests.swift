import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import PaydayCheck

struct ProAccessRulesTests {
    @Test func freeLimit() {
        #expect(ProAccess.canAdd(realPayslipCount: 0, isPro: false))
        #expect(ProAccess.canAdd(realPayslipCount: 2, isPro: false))
        #expect(!ProAccess.canAdd(realPayslipCount: 3, isPro: false))
        #expect(ProAccess.canAdd(realPayslipCount: 500, isPro: true))
    }

    @Test func renewalStatesThatGrantAccess() {
        #expect(ProAccess.grantsAccess([.subscribed]))
        #expect(ProAccess.grantsAccess([.inGracePeriod]))
        #expect(ProAccess.grantsAccess([.inBillingRetryPeriod]))
        #expect(!ProAccess.grantsAccess([.expired]))
        #expect(!ProAccess.grantsAccess([.revoked]))
        #expect(!ProAccess.grantsAccess([]))
        #expect(ProAccess.grantsAccess([.expired, .subscribed]))
    }
}

/// Runs against PaydayCheck.storekit, so it also proves the config file, product IDs
/// and group ID in code all match.
@Suite(.serialized)
struct StoreKitConfigTests {
    @Test func productsLoadWithTrialOnYearly() async throws {
        let session = try SKTestSession(configurationFileNamed: "PaydayCheck")
        session.disableDialogs = true
        session.clearTransactions()

        let products = try await loadProducts(ProAccess.productIDs)
        #expect(Set(products.map(\.id)) == Set(ProAccess.productIDs))
        #expect(products.allSatisfy { $0.subscription?.subscriptionGroupID == ProAccess.groupID })

        let yearly = try #require(products.first { $0.id == "app.paydaycheck.pro.yearly" })
        #expect(yearly.subscription?.introductoryOffer?.paymentMode == .freeTrial)
        let monthly = try #require(products.first { $0.id == "app.paydaycheck.pro.monthly" })
        #expect(monthly.subscription?.introductoryOffer == nil)
    }

    @Test @MainActor func purchaseUnlocksProAndExpiryLocksIt() async throws {
        let session = try SKTestSession(configurationFileNamed: "PaydayCheck")
        session.disableDialogs = true
        session.clearTransactions()

        let monthly = try #require(try await loadProducts(["app.paydaycheck.pro.monthly"]).first)
        let result = try await monthly.purchase()
        guard case .success(.verified(let transaction)) = result else {
            Issue.record("Purchase did not succeed: \(result)")
            return
        }
        await transaction.finish()

        let access = ProAccess()
        access.update(from: try await Product.SubscriptionInfo.status(for: ProAccess.groupID))
        #expect(access.isPro)

        // Turn off auto-renew first, or the test store renews the subscription straight away.
        try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
        try session.expireSubscription(productIdentifier: monthly.id)
        var expired = false
        for _ in 0..<20 where !expired {
            expired = !ProAccess.grantsAccess(try await currentStates())
            if !expired { try await Task.sleep(for: .milliseconds(100)) }
        }
        #expect(expired)
        access.update(from: try await Product.SubscriptionInfo.status(for: ProAccess.groupID))
        #expect(!access.isPro)
    }

    /// The test store sometimes needs a moment after starting before it answers.
    private func loadProducts(_ ids: [String]) async throws -> [Product] {
        for _ in 0..<10 {
            let products = try await Product.products(for: ids)
            if products.count == ids.count { return products }
            try await Task.sleep(for: .milliseconds(200))
        }
        return try await Product.products(for: ids)
    }

    private func currentStates() async throws -> [Product.SubscriptionInfo.RenewalState] {
        try await Product.SubscriptionInfo.status(for: ProAccess.groupID).map(\.state)
    }
}
