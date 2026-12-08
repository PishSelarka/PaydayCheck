import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(ProAccess.self) private var pro
    @Query(sort: \PaySlip.payday, order: .reverse) private var slips: [PaySlip]
    @State private var addRequest: AddRequest?
    @State private var showingSettings = false
    @State private var paywallReason: PaywallReason?

    private var realPayslipCount: Int { slips.filter { !$0.isSample }.count }

    var body: some View {
        NavigationStack {
            Group {
                if slips.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("Payday Check")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add payslip", systemImage: "plus", action: addTapped)
                }
            }
            .sheet(item: $addRequest) { AddPayslipView(sharedPDF: $0.sharedPDF) }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(item: $paywallReason) { PaywallView(reason: $0.text) }
            .navigationDestination(for: PaySlip.self) { PayslipDetailView(slip: $0) }
        }
        .onOpenURL(perform: openShared)
    }

    /// A payslip PDF sent from Mail, Files or another app with "Open in Payday Check".
    private func openShared(_ url: URL) {
        guard let data = PDFReader.loadSharedFile(at: url) else { return }
        let wasPresenting = addRequest != nil || showingSettings || paywallReason != nil
        addRequest = nil
        showingSettings = false
        paywallReason = nil
        Task {
            // A new sheet can't open until the one on screen has finished closing.
            if wasPresenting { try? await Task.sleep(for: .milliseconds(700)) }
            guard pro.canAdd(realPayslipCount: realPayslipCount) else {
                paywallReason = .limitReached
                return
            }
            addRequest = AddRequest(sharedPDF: data)
        }
    }

    private func addTapped() {
        if pro.canAdd(realPayslipCount: realPayslipCount) {
            addRequest = AddRequest()
        } else {
            paywallReason = .limitReached
        }
    }

    /// One add sheet, optionally carrying a shared PDF. An item sheet, not isPresented,
    /// so the sheet always gets the PDF it was opened with.
    private struct AddRequest: Identifiable {
        let id = UUID()
        var sharedPDF: Data? = nil
    }

    private enum PaywallReason: String, Identifiable {
        case limitReached, browsing
        var id: String { rawValue }
        var text: String? {
            switch self {
            case .limitReached: "You've used your \(ProAccess.freeLimit) free payslips. Go Pro to keep tracking every pay."
            case .browsing: nil
            }
        }
    }

    private var list: some View {
        List {
            Section { SummaryCard(slips: slips) }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

            ForEach(PaySlip.Status.allCases, id: \.self) { status in
                let group = slips.filter { $0.status() == status }
                if !group.isEmpty {
                    Section(status.title) {
                        ForEach(group) { slip in
                            NavigationLink(value: slip) { PayslipRow(slip: slip) }
                        }
                        .onDelete { offsets in delete(offsets.map { group[$0] }) }
                    }
                }
            }

            if !pro.isPro {
                Section {
                    Button {
                        paywallReason = .browsing
                    } label: {
                        HStack {
                            Label("Free plan: \(min(realPayslipCount, ProAccess.freeLimit)) of \(ProAccess.freeLimit) payslips",
                                  systemImage: "star.circle")
                            Spacer()
                            Text("Go Pro").fontWeight(.semibold)
                        }
                    }
                }
            }

            Section {
                Text("Payday Check is not affiliated with the ATO or any super fund and is not financial advice. Due dates skip weekends and national public holidays only.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Is your super being paid?", systemImage: "banknote")
        } description: {
            Text("Since 1 July 2026 your employer must pay super with every pay. It has to reach your fund within 7 business days. Add a payslip and we'll remind you to check.")
        } actions: {
            Button("Add your first payslip", action: addTapped)
                .buttonStyle(.borderedProminent)
            Button("Try with sample payslips") { SampleData.insert(into: context) }
        }
    }

    private func delete(_ items: [PaySlip]) {
        for slip in items {
            ReminderScheduler.cancel(for: slip)
            context.delete(slip)
        }
    }
}

private struct SummaryCard: View {
    let slips: [PaySlip]

    var body: some View {
        let fyStart = SuperRules.financialYearStart(for: .now)
        let thisYear = slips.filter { $0.payday >= fyStart }
        let total = thisYear.reduce(Decimal(0)) { $0 + $1.superOnSlip }
        let received = thisYear.filter { $0.status() == .received }.reduce(Decimal(0)) { $0 + $1.superOnSlip }
        let attention = slips.filter { [.missing, .checkNow].contains($0.status()) }.count

        VStack(alignment: .leading, spacing: 12) {
            Text("This financial year")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading) {
                    Text(Money.format(received)).font(.title.bold()).monospacedDigit()
                    Text("confirmed in your fund").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(Money.format(total)).font(.title3.weight(.semibold)).monospacedDigit()
                    Text("on payslips").font(.caption).foregroundStyle(.secondary)
                }
            }
            if attention > 0 {
                Label("\(attention) \(attention == 1 ? "payment needs" : "payments need") checking",
                      systemImage: "bell.badge.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            } else {
                Label("Nothing to check right now", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(.green)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct PayslipRow: View {
    let slip: PaySlip

    var body: some View {
        let status = slip.status()
        HStack(spacing: 12) {
            Image(systemName: status.symbol)
                .foregroundStyle(status.tint)
                .font(.title3)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(slip.employer).font(.headline)
                Text(subtitle(status)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.format(slip.superOnSlip)).monospacedDigit()
                if slip.shortfall != nil {
                    Text("Under 12%").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func subtitle(_ status: PaySlip.Status) -> String {
        let paid = slip.payday.formatted(.dateTime.day().month(.abbreviated))
        let due = slip.dueDate.formatted(.dateTime.day().month(.abbreviated))
        switch status {
        case .waiting: return "Paid \(paid) · due in fund by \(due)"
        case .checkNow: return "Paid \(paid) · was due \(due)"
        case .missing: return "Paid \(paid) · not in fund"
        case .received: return "Paid \(paid) · received"
        }
    }
}

extension PaySlip.Status {
    var tint: Color {
        switch self {
        case .missing: .red
        case .checkNow: .orange
        case .waiting: .secondary
        case .received: .green
        }
    }
}

#Preview {
    DashboardView()
        .environment(ProAccess())
        .modelContainer(for: PaySlip.self, inMemory: true)
}
