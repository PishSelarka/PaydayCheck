import UIKit
import Vision

/// On-device OCR. Nothing leaves the phone.
enum TextRecognizer {
    enum Failure: Error { case unreadableImage }

    struct Fragment: Sendable {
        var text: String
        var minX: Double
        var midY: Double
        var height: Double
    }

    static func lines(in image: UIImage) async throws -> [String] {
        guard let cgImage = image.cgImage else { throw Failure.unreadableImage }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "en-AU")]
        request.usesLanguageCorrection = false // keeps numbers intact
        let observations = try await request.perform(on: cgImage, orientation: image.cgOrientation)
        let fragments: [Fragment] = observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox.cgRect
            return Fragment(text: text, minX: box.minX, midY: box.midY, height: box.height)
        }
        return joinRows(fragments)
    }

    /// Payslips are tables: "Superannuation" on the left, "$240.00" on the right.
    /// Vision reads those as separate pieces, so pieces on the same row are joined
    /// left-to-right into one line. Coordinates are normalised with origin bottom-left.
    static func joinRows(_ fragments: [Fragment]) -> [String] {
        let sorted = fragments.sorted { $0.midY > $1.midY }
        var rows: [[Fragment]] = []
        for fragment in sorted {
            if let last = rows.last?.first,
               abs(last.midY - fragment.midY) < max(last.height, fragment.height) * 0.5 {
                rows[rows.count - 1].append(fragment)
            } else {
                rows.append([fragment])
            }
        }
        return rows.map { row in
            row.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: "  ")
        }
    }
}

private extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
