import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct AddPayslipView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PaySlip.createdAt, order: .reverse) private var existing: [PaySlip]

    /// A PDF another app sent with "Open in Payday Check", read as soon as the screen opens.
    var sharedPDF: Data? = nil
    @State private var didReadSharedPDF = false

    @State private var employer = ""
    @State private var payday = Date.now
    @State private var ordinaryText = ""
    @State private var superText = ""
    @State private var isFirstPay = false
    @State private var imageData: Data?

    @State private var showingScanner = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showingPDFPicker = false
    @State private var lockedPDF: Data?
    @State private var askingPassword = false
    @State private var pdfPassword = ""
    @State private var isReading = false
    @State private var scanMessage: String?
    /// Fields the last reading filled in. A new payslip clears these if it doesn't have them,
    /// so values from an earlier payslip never stay behind.
    @State private var autoFilled: Set<AutoField> = []
    private enum AutoField { case payday, superAmount, ordinaryEarnings }
    /// The employer name the app put in (from the last payslip or a reading). Anything
    /// else in the field was typed, and a reading never replaces typing.
    @State private var autoEmployer: String?
    @State private var employerFromReading = false

    var body: some View {
        NavigationStack {
            Form {
                scanSection

                Section("Payslip") {
                    TextField("Employer", text: $employer)
                        .textContentType(.organizationName)
                    DatePicker("Payday", selection: $payday, displayedComponents: .date)
                    LabeledContent("Super on payslip") {
                        TextField("0.00", text: $superText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent {
                        TextField("Optional", text: $ordinaryText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Ordinary earnings")
                            Text("Usually base pay, not overtime").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Toggle("First pay with this employer", isOn: $isFirstPay)
                }

                checkSection
            }
            .navigationTitle("Add payslip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .fullScreenCover(isPresented: $showingScanner) {
                DocumentScanner { image in Task { await read(image) } }
                    .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        await read(image)
                    } else {
                        scanMessage = "Couldn't open that photo."
                    }
                    photoItem = nil
                }
            }
            .fileImporter(isPresented: $showingPDFPicker, allowedContentTypes: [.pdf]) { result in
                importPDF(result)
            }
            .alert("This PDF has a password", isPresented: $askingPassword) {
                SecureField("Password", text: $pdfPassword)
                Button("Open") {
                    let password = pdfPassword
                    pdfPassword = ""
                    if let data = lockedPDF { Task { await readPDF(data, password: password) } }
                }
                Button("Cancel", role: .cancel) {
                    pdfPassword = ""
                    lockedPDF = nil
                }
            } message: {
                Text("Type the password for your payslip PDF. It's only used to open the file on your iPhone and isn't saved.")
            }
            .onAppear {
                if employer.isEmpty, let last = existing.first {
                    employer = last.employer
                    autoEmployer = last.employer
                }
            }
            .task {
                guard let sharedPDF, !didReadSharedPDF else { return }
                didReadSharedPDF = true
                await readPDF(sharedPDF)
            }
        }
    }

    // MARK: Sections

    private var scanSection: some View {
        Section {
            if DocumentScanner.isAvailable {
                Button("Scan payslip", systemImage: "doc.viewfinder") { showingScanner = true }
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose payslip photo or screenshot", systemImage: "photo")
            }
            Button("Choose payslip PDF", systemImage: "doc.text") { showingPDFPicker = true }
            if isReading {
                HStack { ProgressView(); Text("Reading payslip…").foregroundStyle(.secondary) }
            } else if let scanMessage {
                Text(scanMessage).font(.footnote).foregroundStyle(.secondary)
            }
        } footer: {
            Text("Read on your iPhone. Your payslip is never uploaded.")
        }
    }

    @ViewBuilder
    private var checkSection: some View {
        let superAmount = Money.parse(superText)
        let ordinary = Money.parse(ordinaryText)
        Section("Check") {
            LabeledContent("Must reach your fund by") {
                Text(SuperRules.dueDate(payday: payday, isFirstPay: isFirstPay), style: .date)
            }
            if let ordinary {
                LabeledContent("12% of ordinary earnings", value: Money.format(SuperRules.expectedSuper(ordinaryEarnings: ordinary)))
            }
            if let superAmount, let gap = SuperRules.shortfall(ordinaryEarnings: ordinary, superOnSlip: superAmount) {
                Label("This payslip shows \(Money.format(gap)) less super than 12%. Check with your employer — some pay items aren't ordinary earnings.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
            if payday < SuperRules.startDate {
                Label("This pay is before 1 July 2026, so the old quarterly deadline applies, not the 7-day rule.",
                      systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Actions

    private var canSave: Bool {
        !employer.trimmingCharacters(in: .whitespaces).isEmpty && (Money.parse(superText) ?? 0) > 0
    }

    private func read(_ image: UIImage) async {
        isReading = true
        defer { isReading = false }
        imageData = image.jpegData(compressionQuality: 0.6)
        do {
            fill(from: try await TextRecognizer.lines(in: image))
        } catch {
            scanMessage = "Couldn't read that image. Please type the amounts in."
        }
    }

    private func importPDF(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            scanMessage = "Couldn't open that file."
            return
        }
        // Files from iCloud Drive or other apps are only readable inside this scope.
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            scanMessage = "Couldn't open that file."
            return
        }
        Task { await readPDF(data) }
    }

    private func readPDF(_ data: Data, password: String? = nil) async {
        isReading = true
        defer { isReading = false }
        do {
            let output = try await PDFReader.read(data, password: password)
            lockedPDF = nil
            imageData = output.preview.jpegData(compressionQuality: 0.6)
            fill(from: output.lines)
        } catch PDFReader.Failure.needsPassword {
            lockedPDF = data
            scanMessage = nil
            askingPassword = true
        } catch PDFReader.Failure.wrongPassword {
            lockedPDF = data
            scanMessage = "That password didn't open the PDF. Try again."
            askingPassword = true
        } catch {
            lockedPDF = nil
            scanMessage = "Couldn't read that PDF. Please type the amounts in."
        }
    }

    private func fill(from lines: [String]) {
        let result = PayslipParser().parse(lines: lines)
        fillEmployer(result.employer)
        if let date = result.payday {
            payday = date
            autoFilled.insert(.payday)
        } else if autoFilled.remove(.payday) != nil {
            payday = .now
        }
        if let amount = result.superAmount {
            superText = Money.plain(amount)
            autoFilled.insert(.superAmount)
        } else if autoFilled.remove(.superAmount) != nil {
            superText = ""
        }
        if let amount = result.ordinaryEarnings {
            ordinaryText = Money.plain(amount)
            autoFilled.insert(.ordinaryEarnings)
        } else if autoFilled.remove(.ordinaryEarnings) != nil {
            ordinaryText = ""
        }
        scanMessage = result.message(linesRead: lines)
    }

    private func fillEmployer(_ name: String?) {
        let typedByUser = !employer.isEmpty && employer != autoEmployer
        guard !typedByUser else { return }
        if let name {
            employer = name
            autoEmployer = name
            employerFromReading = true
        } else if employerFromReading {
            // The name read from the previous document doesn't belong to this one:
            // go back to the most recent saved payslip's employer, if there is one.
            employer = existing.first?.employer ?? ""
            autoEmployer = employer.isEmpty ? nil : employer
            employerFromReading = false
        }
    }

    private func save() {
        guard let superAmount = Money.parse(superText) else { return }
        let slip = PaySlip(
            employer: employer.trimmingCharacters(in: .whitespaces),
            payday: payday,
            ordinaryEarnings: Money.parse(ordinaryText),
            superOnSlip: superAmount,
            isFirstPayWithEmployer: isFirstPay,
            imageData: imageData
        )
        context.insert(slip)
        Task {
            if await ReminderScheduler.requestPermission() {
                await ReminderScheduler.schedule(for: slip)
            }
        }
        dismiss()
    }
}

#Preview {
    AddPayslipView()
        .modelContainer(for: PaySlip.self, inMemory: true)
}
