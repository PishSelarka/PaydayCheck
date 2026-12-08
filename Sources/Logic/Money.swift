import Foundation

enum Money {
    static let locale = Locale(identifier: "en_AU")

    static func format(_ value: Decimal) -> String {
        value.formatted(.currency(code: "AUD").locale(locale))
    }

    /// Accepts "1,234.50", "$1234.5", " 240 ".
    static func parse(_ text: String) -> Decimal? {
        let cleaned = text
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty, let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              value >= 0 else { return nil }
        return value
    }

    static func plain(_ value: Decimal) -> String {
        SuperRules.roundCents(value).formatted(
            .number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))
        )
    }
}
