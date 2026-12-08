import Foundation
import Testing
import UIKit
@testable import PaydayCheck

/// Payslip-shaped PDFs, labels on the left and amounts on the right, like payroll systems make.
private let rows: [(String, String)] = [
    ("Sunrise Bakery Pty Ltd", "Payslip"),
    ("Pay date", "27/11/2026"),
    ("Ordinary time earnings", "$1,850.50"),
    ("Superannuation guarantee", "$222.06"),
    ("YTD superannuation", "$2,442.66"),
    ("Net pay", "$1,512.40"),
]

private let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842) // A4

private func textPDF(password: String? = nil) -> Data {
    let format = UIGraphicsPDFRendererFormat()
    if let password {
        format.documentInfo = [
            kCGPDFContextUserPassword as String: password,
            kCGPDFContextOwnerPassword as String: password,
        ]
    }
    return UIGraphicsPDFRenderer(bounds: pageBounds, format: format).pdfData { context in
        context.beginPage()
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12)]
        for (index, row) in rows.enumerated() {
            let y = 80 + CGFloat(index) * 26
            (row.0 as NSString).draw(at: CGPoint(x: 50, y: y), withAttributes: attributes)
            (row.1 as NSString).draw(at: CGPoint(x: 420, y: y), withAttributes: attributes)
        }
    }
}

/// A "scanned" PDF: the payslip is only a picture, with no text in the file.
private func scannedPDF() -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    let picture = UIGraphicsImageRenderer(size: pageBounds.size, format: format).image { context in
        UIColor.white.setFill()
        context.fill(pageBounds)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 18)]
        for (index, row) in rows.enumerated() {
            let y = 80 + CGFloat(index) * 36
            (row.0 as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: attributes)
            (row.1 as NSString).draw(at: CGPoint(x: 400, y: y), withAttributes: attributes)
        }
    }
    return UIGraphicsPDFRenderer(bounds: pageBounds).pdfData { context in
        context.beginPage()
        picture.draw(in: pageBounds)
    }
}

private func expectSunriseValues(_ lines: [String]) {
    let result = PayslipParser().parse(lines: lines)
    let payday = BusinessDays.appCalendar.date(from: DateComponents(year: 2026, month: 11, day: 27))
    #expect(result.payday == payday)
    #expect(result.superAmount == Decimal(string: "222.06"))
    #expect(result.ordinaryEarnings == Decimal(string: "1850.50"))
}

struct PDFReaderTests {
    @Test func readsTextPDFWithoutOCR() async throws {
        let data = textPDF()
        let document = try PDFReader.open(data, password: nil)
        let lines = PDFReader.textLines(in: document)
        #expect(PDFReader.hasText(lines))
        // Label and amount on one row end up on one line, which the parser relies on.
        #expect(lines.contains { $0.contains("Superannuation guarantee") && $0.contains("$222.06") })

        let output = try await PDFReader.read(data)
        expectSunriseValues(output.lines)
        #expect(output.preview.size.width == 1600)
    }

    @Test func fallsBackToOCRForScannedPDF() async throws {
        let data = scannedPDF()
        let document = try PDFReader.open(data, password: nil)
        #expect(!PDFReader.hasText(PDFReader.textLines(in: document)))

        let output = try await PDFReader.read(data)
        expectSunriseValues(output.lines)
    }

    @Test func asksForPasswordOfLockedPDF() async throws {
        let data = textPDF(password: "2711")
        await #expect(throws: PDFReader.Failure.needsPassword) { try await PDFReader.read(data) }
        await #expect(throws: PDFReader.Failure.wrongPassword) { try await PDFReader.read(data, password: "0000") }
        let output = try await PDFReader.read(data, password: "2711")
        expectSunriseValues(output.lines)
    }

    @Test func deletesSharedCopyFromInboxAfterReading() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let inbox = root.appending(path: "Inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let shared = inbox.appending(path: "payslip.pdf")
        try textPDF().write(to: shared)
        #expect(PDFReader.loadSharedFile(at: shared, inboxes: [inbox]) != nil)
        #expect(!FileManager.default.fileExists(atPath: shared.path))

        // A file outside the inbox belongs to someone else and is left alone.
        let elsewhere = root.appending(path: "keep.pdf")
        try textPDF().write(to: elsewhere)
        #expect(PDFReader.loadSharedFile(at: elsewhere, inboxes: [inbox]) != nil)
        #expect(FileManager.default.fileExists(atPath: elsewhere.path))

        let notPDF = inbox.appending(path: "photo.jpg")
        try Data([0xFF, 0xD8]).write(to: notPDF)
        #expect(PDFReader.loadSharedFile(at: notPDF, inboxes: [inbox]) == nil)
        #expect(PDFReader.loadSharedFile(at: URL(string: "https://example.com/a.pdf")!, inboxes: [inbox]) == nil)
    }

    @Test func rejectsFileThatIsNotAPDF() async {
        await #expect(throws: PDFReader.Failure.unreadable) {
            try await PDFReader.read(Data("not a pdf".utf8))
        }
    }
}
