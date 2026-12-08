import SwiftUI
import StoreKit

/// Apple's SubscriptionStoreView draws prices, the free trial, renewal terms and Restore,
/// which keeps the paywall in line with App Review guideline 3.1.2.
struct PaywallView: View {
    /// Shown under the title when the paywall opens because a limit was hit.
    var reason: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(groupID: ProAccess.groupID) {
            PaywallHeader(reason: reason)
        }
        .subscriptionStoreControlStyle(.prominentPicker)
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .cancellation)
        .subscriptionStorePolicyDestination(url: AppLinks.terms, for: .termsOfService)
        .modifier(PrivacyPolicyLink(url: AppLinks.privacyPolicy))
        .onInAppPurchaseCompletion { _, result in
            if case .success(.success(.verified(let transaction))) = result {
                await transaction.finish()
                dismiss()
            }
        }
    }
}

private struct PaywallHeader: View {
    let reason: String?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Payday Check Pro")
                .font(.largeTitle.bold())
            if let reason {
                Text(reason)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 12) {
                Feature(symbol: "infinity", text: "Track every payslip, all year")
                Feature(symbol: "bell.badge", text: "A reminder after every payday")
                Feature(symbol: "exclamationmark.triangle", text: "Spot super paid under 12%")
                Feature(symbol: "lock.iphone", text: "Your payslips stay on your iPhone")
            }
            .padding(.top, 4)
        }
        .padding(.horizontal)
        .padding(.top, 24)
    }
}

private struct Feature: View {
    let symbol: String
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28)
        }
        .font(.body)
    }
}

private struct PrivacyPolicyLink: ViewModifier {
    let url: URL?

    func body(content: Content) -> some View {
        if let url {
            content.subscriptionStorePolicyDestination(url: url, for: .privacyPolicy)
        } else {
            content
        }
    }
}

#Preview {
    PaywallView(reason: "You've used your 3 free payslips.")
}
