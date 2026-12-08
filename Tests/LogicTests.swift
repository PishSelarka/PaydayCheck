import Foundation
import Testing
@testable import PaydayCheck

private let cal = BusinessDays.appCalendar
private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d))!
}

struct BusinessDaysTests {
    let bd = BusinessDays()

    @Test func easterDates() {
        #expect(bd.easterSunday(2026) == day(2026, 4, 5))
        #expect(bd.easterSunday(2027) == day(2027, 3, 28))
    }

    @Test func plainWeek() {
        // Friday 3 July 2026 + 7 business days = Tuesday 14 July.
        #expect(bd.adding(7, to: day(2026, 7, 3)) == day(2026, 7, 14))
    }

    @Test func overChristmasAndNewYear() {
        // 2026: Christmas is Friday, Boxing Day Saturday → Monday 28 is the holiday.
        // Wed 23 Dec: 24, 29, 30, 31, (1 Jan hol), 4, 5, 6 → Wed 6 Jan 2027.
        #expect(bd.adding(7, to: day(2026, 12, 23)) == day(2027, 1, 6))
        #expect(!bd.isBusinessDay(day(2026, 12, 28)))
    }

    @Test func easterSkipped() {
        // Thursday 25 Mar 2027: skip Good Friday 26, weekend, Easter Monday 29.
        #expect(bd.adding(1, to: day(2027, 3, 25)) == day(2027, 3, 30))
    }

    @Test func australiaDayOnWeekendMovesToMonday() {
        // 26 Jan 2025 was a Sunday.
        #expect(!bd.isBusinessDay(day(2025, 1, 27)))
    }
}

struct SuperRulesTests {
    @Test func expectedAndShortfall() {
        #expect(SuperRules.expectedSuper(ordinaryEarnings: 2000) == 240)
        #expect(SuperRules.shortfall(ordinaryEarnings: 2000, superOnSlip: 240) == nil)
        #expect(SuperRules.shortfall(ordinaryEarnings: 2000, superOnSlip: 239.97) == nil) // rounding tolerance
        #expect(SuperRules.shortfall(ordinaryEarnings: 2000, superOnSlip: 220) == 20)
        #expect(SuperRules.shortfall(ordinaryEarnings: nil, superOnSlip: 100) == nil)
    }

    @Test func roundsToCents() {
        #expect(SuperRules.expectedSuper(ordinaryEarnings: 1850.55) == Decimal(string: "222.07"))
    }

    @Test func newEmployeeGetsTwentyDays() {
        let normal = SuperRules.dueDate(payday: day(2026, 7, 3), isFirstPay: false)
        let first = SuperRules.dueDate(payday: day(2026, 7, 3), isFirstPay: true)
        #expect(normal == day(2026, 7, 14))
        #expect(first == day(2026, 7, 31))
    }

    @Test func financialYear() {
        #expect(SuperRules.financialYearStart(for: day(2026, 12, 4)) == day(2026, 7, 1))
        #expect(SuperRules.financialYearStart(for: day(2027, 3, 1)) == day(2026, 7, 1))
        #expect(SuperRules.financialYearStart(for: day(2026, 7, 1)) == day(2026, 7, 1))
    }
}

struct PayslipParserTests {
    let parser = PayslipParser()

    @Test func tablePayslip() {
        let result = parser.parse(lines: [
            "ACME PTY LTD  ABN 12 345 678 901",
            "Pay Date: 03/07/2026",
            "Gross Pay  2,000.00  52,000.00",
            "Superannuation Guarantee 12%  240.00  6,240.00",
            "Super Fund: AustralianSuper",
        ])
        #expect(result.payday == day(2026, 7, 3))
        #expect(result.ordinaryEarnings == 2000)
        #expect(result.superAmount == 240)
    }

    @Test func labelAndValueOnSeparateLines() {
        let result = parser.parse(lines: ["Pay date", "14/08/2026", "Ordinary hours", "1,850.50", "Super", "222.06"])
        #expect(result.payday == day(2026, 8, 14))
        #expect(result.ordinaryEarnings == Decimal(string: "1850.50"))
        #expect(result.superAmount == Decimal(string: "222.06"))
    }

    @Test func skipsYearToDate() {
        let result = parser.parse(lines: ["Super YTD 6,240.00", "Employer super 240.00"])
        #expect(result.superAmount == 240)
    }

    @Test func writtenDate() {
        let result = parser.parse(lines: ["Payment date 7 Aug 2026"])
        #expect(result.payday == day(2026, 8, 7))
    }

    @Test func ignoresPercentagesAndWholeNumbers() {
        #expect(PayslipParser.amounts(in: "SG 12% on 38 hours  $240.00") == [240])
    }

    @Test func nothingFound() {
        #expect(parser.parse(lines: ["Hello", "World"]) == .init())
    }
}

struct TextRecognizerTests {
    @Test func joinsFragmentsOnTheSameRow() {
        let lines = TextRecognizer.joinRows([
            .init(text: "240.00", minX: 0.7, midY: 0.501, height: 0.02),
            .init(text: "Superannuation", minX: 0.1, midY: 0.5, height: 0.02),
            .init(text: "Pay date 03/07/2026", minX: 0.1, midY: 0.8, height: 0.02),
        ])
        #expect(lines == ["Pay date 03/07/2026", "Superannuation  240.00"])
    }
}

struct MoneyTests {
    @Test func parsing() {
        #expect(Money.parse("$1,234.50") == Decimal(string: "1234.50"))
        #expect(Money.parse(" 240 ") == 240)
        #expect(Money.parse("") == nil)
        #expect(Money.parse("abc") == nil)
        #expect(Money.parse("-5") == nil)
    }

    @Test func plainKeepsTwoDecimals() {
        #expect(Money.plain(Decimal(string: "1850.5")!) == "1850.50")
        #expect(Money.plain(1234) == "1234.00")
    }
}

struct RatingPromptTests {
    @Test func waitsForSecondConfirmation() {
        #expect(!RatingPrompt.shouldAsk(confirmations: 1, lastAskedVersion: nil, currentVersion: "1.0"))
        #expect(RatingPrompt.shouldAsk(confirmations: 2, lastAskedVersion: nil, currentVersion: "1.0"))
    }

    @Test func asksOncePerVersion() {
        #expect(!RatingPrompt.shouldAsk(confirmations: 5, lastAskedVersion: "1.0", currentVersion: "1.0"))
        #expect(RatingPrompt.shouldAsk(confirmations: 5, lastAskedVersion: "1.0", currentVersion: "1.1"))
    }

    @Test func recordsConfirmationsAndAskedVersion() throws {
        let suite = "RatingPromptTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(!RatingPrompt.recordConfirmation(defaults: defaults, currentVersion: "1.0"))
        #expect(RatingPrompt.recordConfirmation(defaults: defaults, currentVersion: "1.0"))
        #expect(!RatingPrompt.recordConfirmation(defaults: defaults, currentVersion: "1.0"))
        #expect(RatingPrompt.recordConfirmation(defaults: defaults, currentVersion: "1.1"))
    }
}

struct ReadMessageTests {
    @Test func saysWhenNothingWasRead() {
        let result = PayslipParser().parse(lines: [])
        #expect(result.message(linesRead: []).hasPrefix("Couldn't find any text"))
    }

    /// A payslip from outside Australia: text is read, but there's no super on it.
    @Test func saysWhenThereIsNoSuper() {
        let lines = ["PAYSLIP FOR SEPTEMBER 2026", "Basic  40000.00", "PF  1800.00", "TOTAL DEDUCTIONS  2200.00"]
        let result = PayslipParser().parse(lines: lines)
        #expect(result.superAmount == nil)
        #expect(result.message(linesRead: lines).contains("No super amount found"))
    }

    @Test func listsWhatWasFilledIn() {
        let lines = ["Pay date: 27/11/2026", "Ordinary hours  1,850.50", "Superannuation 12%  222.06"]
        let message = PayslipParser().parse(lines: lines).message(linesRead: lines)
        #expect(message == "Filled in payday, super, earnings. Please check they match your payslip.")
    }
}

struct EmployerParsingTests {
    private func employer(_ lines: [String]) -> String? {
        PayslipParser().parse(lines: lines).employer
    }

    @Test func findsCompanyNameAtTopOfPayslip() {
        // OCR and PDF rows join pieces with two spaces.
        #expect(employer(["SUNRISE BAKERY PTY LTD  SAMPLE FOR APP REVIEW", "Payslip"]) == "Sunrise Bakery Pty Ltd")
        #expect(employer(["SUNRISE BAKERY PTY LTD Payslip"]) == "Sunrise Bakery Pty Ltd")
        #expect(employer(["Coastal Builders Pty. Ltd. ABN 12 345 678 901"]) == "Coastal Builders Pty. Ltd")
    }

    @Test func labelledEmployerWins() {
        #expect(employer(["Employer: Harbour Cafe", "Payroll by Example Software Pty Ltd"]) == "Harbour Cafe")
        #expect(employer(["Employer  Harbour Cafe"]) == "Harbour Cafe")
        #expect(employer(["Company Name: Green Gardens"]) == "Green Gardens")
    }

    @Test func ignoresSuperFundsAndOtherLabels() {
        #expect(employer(["Super fund: AustralianSuper Pty Ltd"]) == nil)
        #expect(employer(["Employer super contribution  240.00"]) == nil)
        #expect(employer(["Employer ABN 12 345 678 901"]) == nil)
        #expect(employer(["Employer  Employee"]) == nil)
        #expect(employer(["Pay date: 27/11/2026", "Superannuation  222.06"]) == nil)
    }

    @Test func messageNamesEmployerFirst() {
        let lines = ["SUNRISE BAKERY PTY LTD", "Pay date: 27/11/2026", "Superannuation 12%  222.06"]
        let message = PayslipParser().parse(lines: lines).message(linesRead: lines)
        #expect(message == "Filled in employer, payday, super. Please check they match your payslip.")
    }
}
