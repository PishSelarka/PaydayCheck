import SwiftUI
import SwiftData
import StoreKit

struct SettingsView: View {
    @Environment(ProAccess.self) private var pro
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var slips: [PaySlip]

    @State private var showingPaywall = false
    @State private var showingManage = false
    @State private var isRestoring = false
    @State private var restoreMessage: String?

    var body: some View {
        let realCount = slips.filter { !$0.isSample }.count
        let sampleCount = slips.count - realCount

        NavigationStack {
            List {
                Section("Payday Check Pro") {
                    if pro.isPro {
                        Label("Pro is active", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Button("Manage subscription") { showingManage = true }
                    } else {
                        LabeledContent("Free plan", value: "\(min(realCount, ProAccess.freeLimit)) of \(ProAccess.freeLimit) payslips")
                        Button("See Pro plans") { showingPaywall = true }
                    }
                    Button {
                        Task { await restore() }
                    } label: {
                        HStack {
                            Text("Restore purchases")
                            if isRestoring { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(isRestoring)
                    if let restoreMessage {
                        Text(restoreMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if sampleCount > 0 {
                    Section {
                        Button("Remove sample payslips", role: .destructive) {
                            for slip in slips where slip.isSample { ReminderScheduler.cancel(for: slip) }
                            SampleData.remove(from: context)
                        }
                    } footer: {
                        Text("Sample payslips don't count toward the free plan.")
                    }
                }

                Section("About") {
                    NavigationLink("Privacy Policy") { PrivacyView() }
                    Link("Terms of Use", destination: AppLinks.terms)
                    Text("Payday Check is not affiliated with the ATO or any super fund and is not financial advice. Your payslips are stored only on this iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showingPaywall) { PaywallView() }
            .manageSubscriptionsSheet(isPresented: $showingManage)
        }
    }

    private func restore() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            // The status task updates `pro` on its own; this message just confirms the tap did something.
            restoreMessage = pro.isPro ? "Your Pro subscription is active." : "No active subscription found for this Apple Account."
        } catch {
            restoreMessage = "Couldn't reach the App Store. Try again later."
        }
    }
}
