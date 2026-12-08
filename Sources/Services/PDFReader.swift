import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Reads payslip PDFs on the device. Nothing leaves the phone.
///
/// Most payroll systems email PDFs that contain real text, which is read directly:
/// exact numbers, no OCR guessing. A scanned PDF has no text, so its first page is
/// drawn as an image and read with OCR instead.
enum PDFReader {
    enum Failure: Error, Equatable {
        case unreadable
        case needsPassword
        case wrongPassword
    }

    struct Output: Sendable {
        var lines: [String]
        /// The first page as an image, kept with the payslip like a scan.
        var preview: UIImage
    }

    /// Payslips are one or two pages. Later pages are usually leave or YTD summaries.
    static let maxPages = 3

    static func read(_ data: Data, password: String? = nil) async throws -> Output {
        let document = try open(data, password: password)
        guard let firstPage = document.page(at: 0) else { throw Failure.unreadable }
        let preview = image(of: firstPage)
        var lines = textLines(in: document)
        if !hasText(lines) {
            lines = try await TextRecognizer.lines(in: preview)
        }
        return Output(lines: lines, preview: preview)
    }

    static func open(_ data: Data, password: String?) throws -> PDFDocument {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else { throw Failure.unreadable }
        if document.isLocked {
            guard let password, !password.isEmpty else { throw Failure.needsPassword }
            guard document.unlock(withPassword: password) else { throw Failure.wrongPassword }
        }
        return document
    }

    /// The PDF's own text, one string per row. Payslips are tables, so pieces on the
    /// same row ("Superannuation" ... "$240.00") are joined the same way as OCR output.
    static func textLines(in document: PDFDocument) -> [String] {
        var lines: [String] = []
        for index in 0..<min(document.pageCount, maxPages) {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0,
                  let selections = page.selection(for: bounds)?.selectionsByLine() else { continue }
            let fragments = selections.compactMap { selection -> TextRecognizer.Fragment? in
                guard let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !text.isEmpty else { return nil }
                let box = selection.bounds(for: page)
                return TextRecognizer.Fragment(
                    text: text,
                    minX: (box.minX - bounds.minX) / bounds.width,
                    midY: (box.midY - bounds.minY) / bounds.height,
                    height: box.height / bounds.height
                )
            }
            lines += TextRecognizer.joinRows(fragments)
        }
        return lines
    }

    /// A scanned PDF may still carry a stray word or page number, so ask for real content.
    static func hasText(_ lines: [String]) -> Bool {
        lines.joined().filter { $0.isLetter || $0.isNumber }.count >= 20
    }

    /// Reads a PDF another app sent with "Open in Payday Check". iOS hands over a copy in
    /// one of the app's inbox folders; that copy is deleted once read, so payslips don't
    /// pile up there.
    /// Returns nil for anything that isn't a readable PDF file.
    static func loadSharedFile(at url: URL, inboxes: [URL] = defaultInboxes) -> Data? {
        guard url.isFileURL,
              UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true else { return nil }
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let data = try? Data(contentsOf: url)
        let path = url.standardizedFileURL.path
        if inboxes.contains(where: { path.hasPrefix($0.standardizedFileURL.path + "/") }) {
            try? FileManager.default.removeItem(at: url)
        }
        return data
    }

    /// Older iOS versions use Documents/Inbox; newer ones use tmp/<bundle ID>-Inbox.
    static var defaultInboxes: [URL] {
        let bundleID = Bundle.main.bundleIdentifier ?? "app.paydaycheck.ios"
        return [
            URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory),
            URL.temporaryDirectory.appending(path: "\(bundleID)-Inbox", directoryHint: .isDirectory),
        ]
    }

    /// Draws a page on white, `width` pixels wide: sharp enough for OCR, small as a JPEG.
    static func image(of page: PDFPage, width: CGFloat = 1600) -> UIImage {
        let bounds = page.bounds(for: .mediaBox)
        let scale = width / max(bounds.width, 1)
        let size = CGSize(width: width, height: (bounds.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let cg = context.cgContext
            // PDF space starts bottom-left; UIKit starts top-left.
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: scale, y: -scale)
            cg.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: cg)
        }
    }
}
