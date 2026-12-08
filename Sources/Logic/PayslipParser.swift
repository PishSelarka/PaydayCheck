import Foundation

/// Pulls the employer, payday, ordinary earnings and super amount out of payslip lines.
/// Lines come from OCR or a PDF's text; pieces on one row are joined with two spaces.
/// Results are suggestions: the user always confirms them in the form.
struct PayslipParser: Sendable {
    struct Result: Equatable, Sendable {
        var payday: Date?
        var ordinaryEarnings: Decimal?
        var superAmount: Decimal?
        var employer: String? = nil
    }

    private static let superKeywords = ["superannuation", "super guarantee", "employer super", "sg contribution", "super"]
    private static let ordinaryKeywords = ["ordinary time earnings", "ordinary earnings", "ote", "ordinary hours", "base pay", "gross pay", "gross earnings", "total gross", "gross"]
    private static let dateKeywords = ["pay date", "payment date", "date paid", "paid on", "pay day", "payday"]
    /// Lines with these words describe something other than this pay's super.
    private static let superExclusions = ["ytd", "year to date", "salary sacrifice", "fund", "member", "abn", "usi"]

    func parse(lines rawLines: [String]) -> Result {
        let lines = rawLines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Result(
            payday: findDate(in: lines),
            ordinaryEarnings: findAmount(in: lines, keywords: Self.ordinaryKeywords, excluding: ["ytd", "year to date"]),
            superAmount: findAmount(in: lines, keywords: Self.superKeywords, excluding: Self.superExclusions),
            employer: findEmployer(in: lines)
        )
    }

    // MARK: Employer

    private static let employerLabels = ["employer name", "employer", "company name", "company", "business name"]
    /// Words that mean a piece of text names something other than the employer,
    /// like the super fund ("AustralianSuper Pty Ltd") or a column heading.
    private static let employerExclusions = ["super", "fund", "abn", "contribution", "payslip", "pay slip",
                                             "pay date", "period", "address", "phone", "email", "bank", "employee"]
    private static let companySuffixRegex = try! NSRegularExpression(pattern: #"\b(pty|ltd|limited)\b"#, options: .caseInsensitive)
    private static let abnRegex = try! NSRegularExpression(pattern: #"\s*\b(abn|acn)\b.*$"#, options: .caseInsensitive)

    /// A labelled name ("Employer: Harbour Cafe") wins. Otherwise the first piece of text,
    /// top of the page first, that names a company ("Sunrise Bakery Pty Ltd").
    private func findEmployer(in lines: [String]) -> String? {
        for line in lines {
            let pieces = Self.pieces(of: line)
            for (index, piece) in pieces.enumerated() {
                let lower = piece.lowercased()
                guard let label = Self.employerLabels.first(where: { lower.hasPrefix($0) }) else { continue }
                var value = String(piece.dropFirst(label.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " :-–").union(.whitespaces))
                if value.isEmpty, index + 1 < pieces.count { value = pieces[index + 1] }
                if let name = Self.cleanEmployer(value) { return name }
            }
        }
        for line in lines {
            for piece in Self.pieces(of: line) {
                let range = NSRange(piece.startIndex..., in: piece)
                // Cut after the last "Pty"/"Ltd", so "SUNRISE BAKERY PTY LTD Payslip" keeps only the name.
                guard let last = Self.companySuffixRegex.matches(in: piece, range: range).last,
                      let end = Range(last.range, in: piece)?.upperBound else { continue }
                if let name = Self.cleanEmployer(String(piece[..<end])) { return name }
            }
        }
        return nil
    }

    private static func pieces(of line: String) -> [String] {
        line.components(separatedBy: "  ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Drops a trailing ABN, rejects anything that isn't a name, and turns
    /// "SUNRISE BAKERY PTY LTD" into "Sunrise Bakery Pty Ltd".
    static func cleanEmployer(_ text: String) -> String? {
        var name = abnRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;-–").union(.whitespaces))
        let lower = name.lowercased()
        let letters = name.filter(\.isLetter).count
        let digits = name.filter(\.isNumber).count
        guard (2...60).contains(name.count), letters >= 2, digits <= letters / 2,
              !employerExclusions.contains(where: { lower.contains($0) }) else { return nil }
        if name == name.uppercased() { name = name.capitalized }
        return name
    }

    // MARK: Amounts

    /// First keyword (in priority order) wins. Amount is taken from the same line,
    /// or the next line when OCR splits the label and the value apart.
    private func findAmount(in lines: [String], keywords: [String], excluding: [String]) -> Decimal? {
        for keyword in keywords {
            for (index, line) in lines.enumerated() {
                let lower = line.lowercased()
                guard containsWord(keyword, in: lower) else { continue }
                if excluding.contains(where: { lower.contains($0) }) { continue }
                if let amount = Self.amounts(in: line).first { return amount }
                if index + 1 < lines.count, let amount = Self.amounts(in: lines[index + 1]).first,
                   !Self.looksLikeLabel(lines[index + 1]) {
                    return amount
                }
            }
        }
        return nil
    }

    private func containsWord(_ keyword: String, in text: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: keyword) + "\\b"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static let amountRegex = try! NSRegularExpression(
        pattern: #"(?<![\d.])\$?\s?(\d{1,3}(?:,\d{3})+\.\d{2}|\d+\.\d{2})(?![\d%])"#
    )

    static func amounts(in line: String) -> [Decimal] {
        let range = NSRange(line.startIndex..., in: line)
        return amountRegex.matches(in: line, range: range).compactMap { match in
            guard let r = Range(match.range(at: 1), in: line) else { return nil }
            let cleaned = line[r].replacingOccurrences(of: ",", with: "")
            return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
        }
    }

    private static func looksLikeLabel(_ line: String) -> Bool {
        line.range(of: "[A-Za-z]{4,}", options: .regularExpression) != nil
    }

    // MARK: Dates

    private static let dateFormats = ["d/M/yyyy", "d/M/yy", "d-M-yyyy", "d.M.yyyy", "d MMM yyyy", "d MMMM yyyy", "yyyy-MM-dd"]

    private static let dateRegex = try! NSRegularExpression(
        pattern: #"\b(\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}|\d{1,2} [A-Za-z]{3,9},? \d{4}|\d{4}-\d{2}-\d{2})\b"#
    )

    private func findDate(in lines: [String]) -> Date? {
        for (index, line) in lines.enumerated() {
            let lower = line.lowercased()
            guard Self.dateKeywords.contains(where: { lower.contains($0) }) else { continue }
            if let date = Self.dates(in: line).first { return date }
            if index + 1 < lines.count, let date = Self.dates(in: lines[index + 1]).first { return date }
        }
        return nil
    }

    static func dates(in line: String) -> [Date] {
        let range = NSRange(line.startIndex..., in: line)
        return dateRegex.matches(in: line, range: range).compactMap { match in
            guard let r = Range(match.range(at: 1), in: line) else { return nil }
            return parseDate(String(line[r]).replacingOccurrences(of: ",", with: ""))
        }
    }

    static func parseDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_AU")
        formatter.calendar = BusinessDays.appCalendar
        formatter.timeZone = BusinessDays.appCalendar.timeZone
        formatter.isLenient = false
        for format in dateFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}

extension PayslipParser.Result {
    /// What the add screen says after reading a payslip, so it's clear what was read and
    /// what still needs typing. `lines` are the text lines the reading found.
    func message(linesRead lines: [String]) -> String {
        if lines.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            return "Couldn't find any text on this payslip. Please type the amounts in."
        }
        var found: [String] = []
        if employer != nil { found.append("employer") }
        if payday != nil { found.append("payday") }
        if superAmount != nil { found.append("super") }
        if ordinaryEarnings != nil { found.append("earnings") }
        if superAmount == nil {
            let filled = found.isEmpty ? "" : "Filled in \(found.joined(separator: ", ")). "
            return filled + "No super amount found. Payday Check reads Australian payslips that show superannuation, so please type it in."
        }
        return "Filled in \(found.joined(separator: ", ")). Please check they match your payslip."
    }
}
