import SwiftUI
import SwiftData
import StoreKit

struct PayslipDetailView: View {
    @Bindable var slip: PaySlip
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @State private var showingGuide = false
    @State private var confirmingDelete = false

    var body: some View {
        let status = slip.status()
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: status.symbol)
                        .font(.largeTitle)
                        .foregroundStyle(status.tint)
                    Text(Money.format(slip.superOnSlip))
                        .font(.largeTitle.bold())
                        .monospacedDigit()
                    Text(status.title).font(.headline).foregroundStyle(status.tint)
                    Text(headline(status))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
            }

            if status != .received {
                Section("Open your super fund's app. Is it there?") {
                    Button("Yes, it's in my fund", systemImage: "checkmark.circle") { markReceived() }
                    Button("No, it's not there", systemImage: "xmark.circle", role: .destructive) { markMissing() }
                }
            }

            Section("Details") {
                LabeledContent("Employer", value: slip.employer)
                LabeledContent("Payday") { Text(slip.payday, style: .date) }
                LabeledContent("Due in fund by") { Text(slip.dueDate, style: .date) }
                if slip.isFirstPayWithEmployer {
                    LabeledContent("Deadline", value: "20 business days (new employee)")
                }
                if let ordinary = slip.ordinaryEarnings {
                    LabeledContent("Ordinary earnings", value: Money.format(ordinary))
                    LabeledContent("12% would be", value: Money.format(SuperRules.expectedSuper(ordinaryEarnings: ordinary)))
                }
                if let received = slip.receivedOn {
                    LabeledContent("Confirmed on") { Text(received, style: .date) }
                }
            }

            if let gap = slip.shortfall {
                Section {
                    Label("Your payslip shows \(Money.format(gap)) less than 12% of your ordinary earnings. Ask your employer how they worked it out.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if status == .missing || status == .checkNow {
                Section {
                    Button("What to do if super is missing", systemImage: "questionmark.circle") { showingGuide = true }
                }
            }

            if let data = slip.imageData, let image = UIImage(data: data) {
                Section("Payslip") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 8))
                        .accessibilityLabel("Payslip photo")
                }
            }

            if status == .received || status == .missing {
                Section {
                    Button("Mark as waiting again") { reset() }
                }
            }

            Section {
                Button("Delete payslip", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(slip.employer)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingGuide) { MissingSuperGuide(slip: slip) }
        .confirmationDialog("Delete this payslip?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                ReminderScheduler.cancel(for: slip)
                context.delete(slip)
                dismiss()
            }
        }
    }

    private func headline(_ status: PaySlip.Status) -> String {
        let due = slip.dueDate.formatted(date: .abbreviated, time: .omitted)
        switch status {
        case .waiting: return "Your employer has until \(due) to get this into your fund. We'll remind you."
        case .checkNow: return "This was due in your fund by \(due). Check your fund's app now."
        case .missing: return "You said this hasn't reached your fund."
        case .received: return "This super reached your fund."
        }
    }

    private func markReceived() {
        slip.receivedOn = .now
        slip.markedMissingOn = nil
        ReminderScheduler.cancel(for: slip)
        askForRatingIfDue()
    }

    /// Sample payslips and screenshot mode never count toward the rating prompt.
    private func askForRatingIfDue() {
        guard !slip.isSample else { return }
        #if DEBUG
        if ScreenshotData.isEnabled { return }
        #endif
        guard RatingPrompt.recordConfirmation() else { return }
        Task {
            // Let the screen show "Received" first, so the prompt follows the good news.
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        }
    }

    private func markMissing() {
        slip.markedMissingOn = .now
        slip.receivedOn = nil
        ReminderScheduler.cancel(for: slip)
        showingGuide = true
    }

    private func reset() {
        slip.receivedOn = nil
        slip.markedMissingOn = nil
        Task { await ReminderScheduler.schedule(for: slip) }
    }
}
