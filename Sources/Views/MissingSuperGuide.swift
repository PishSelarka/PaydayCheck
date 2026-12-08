import SwiftUI

/// Steps from Moneysmart and the ATO for when super hasn't arrived.
struct MissingSuperGuide: View {
    let slip: PaySlip
    @Environment(\.dismiss) private var dismiss

    private var employerMessage: String {
        let paid = slip.payday.formatted(date: .long, time: .omitted)
        return """
        Hi, I can't see the super for my pay on \(paid) (\(Money.format(slip.superOnSlip)) on my payslip) in my super fund yet. \
        Could you tell me the date it was paid, which fund it was sent to, and the amount? Thanks.
        """
    }

    var body: some View {
        NavigationStack {
            List {
                step(1, "Give it a day or two",
                     "Funds can take a short time to show a payment after they receive it. Check your fund's app again tomorrow.")

                Section {
                    stepHeader(2, "Ask your employer")
                    Text("Ask when they paid it, which fund they paid it to, and how much.")
                        .foregroundStyle(.secondary)
                    ShareLink(item: employerMessage) {
                        Label("Send a ready-made message", systemImage: "square.and.arrow.up")
                    }
                }

                step(3, "Check the ATO app",
                     "In the ATO app, open the Super tab and tap View employer contributions. The Employment tab shows what your employer reported they owe you.")

                Section {
                    stepHeader(4, "Report it to the ATO")
                    Text("If your employer doesn't fix it, use the ATO's report unpaid super tool.")
                        .foregroundStyle(.secondary)
                    Link(destination: URL(string: "https://moneysmart.gov.au/how-super-works/what-is-payday-super")!) {
                        Label("Moneysmart: Payday Super", systemImage: "safari")
                    }
                    Link(destination: URL(string: "https://www.ato.gov.au/businesses-and-organisations/super-for-employers/about-payday-super")!) {
                        Label("ATO: How Payday Super works", systemImage: "safari")
                    }
                }

                Section {
                    Text("General information only, not financial or legal advice. Payday Check is not affiliated with the ATO.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle("Super not arrived")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        Section {
            stepHeader(number, title)
            Text(detail).foregroundStyle(.secondary)
        }
    }

    private func stepHeader(_ number: Int, _ title: String) -> some View {
        Label {
            Text(title).font(.headline)
        } icon: {
            Image(systemName: "\(number).circle.fill").foregroundStyle(.tint)
        }
    }
}
