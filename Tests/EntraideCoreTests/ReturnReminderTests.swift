import Foundation
import XCTest
@testable import EntraideCore

/// Prêt de test : la tente de Chloé empruntée par Alice.
func makeLoan(
    status: LoanStatus,
    startDate: String = "2026-12-18",
    endDate: String = "2026-12-24",
    extension loanExtension: LoanExtension? = nil,
    returnedAt: Date? = nil
) -> Loan {
    Loan(
        id: "l-1", itemId: "i-tente", lenderId: "u-chloe", borrowerId: "u-alice",
        startDate: LocalDay(string: startDate)!, endDate: LocalDay(string: endDate)!,
        message: nil, refusalReason: nil,
        status: status, overdue: false,
        extension: loanExtension,
        createdAt: Date(timeIntervalSince1970: 0),
        handedOverAt: nil, returnedAt: returnedAt
    )
}

func utc(_ raw: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: raw)!
}

func calendar(_ timeZone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone)!
    return calendar
}

final class ReturnReminderTests: XCTestCase {
    func testFireDateIsTheEveAtSixPMLocalTime() {
        let date = ReturnReminder.fireDate(endDate: LocalDay(string: "2026-12-24")!, calendar: calendar("Europe/Paris"))
        XCTAssertEqual(date, utc("2026-12-23T17:00:00Z"))
    }

    func testFireDateCrossesMonthAndYear() {
        let paris = calendar("Europe/Paris")
        XCTAssertEqual(ReturnReminder.fireDate(endDate: LocalDay(string: "2027-01-01")!, calendar: paris), utc("2026-12-31T17:00:00Z"))
        XCTAssertEqual(ReturnReminder.fireDate(endDate: LocalDay(string: "2027-03-01")!, calendar: paris), utc("2027-02-28T17:00:00Z"))
    }

    func testFireDateFollowsTimeZoneAndDaylightSaving() {
        XCTAssertEqual(
            ReturnReminder.fireDate(endDate: LocalDay(string: "2026-12-24")!, calendar: calendar("America/New_York")),
            utc("2026-12-23T23:00:00Z")
        )
        // Passage à l'heure d'été à Paris le 28 mars 2027 : 18 h = 16 h UTC.
        XCTAssertEqual(
            ReturnReminder.fireDate(endDate: LocalDay(string: "2027-03-29")!, calendar: calendar("Europe/Paris")),
            utc("2027-03-28T16:00:00Z")
        )
    }

    func testFireDateIgnoresNonGregorianUserCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "Europe/Paris")!
        XCTAssertEqual(ReturnReminder.fireDate(endDate: LocalDay(string: "2026-12-24")!, calendar: buddhist), utc("2026-12-23T17:00:00Z"))
    }

    func testMakeSchedulesForBorrowerOfHandedOverLoan() {
        let reminder = ReturnReminder.make(
            for: makeLoan(status: .handedOver), userId: "u-alice",
            now: utc("2026-12-20T10:00:00Z"), calendar: calendar("Europe/Paris")
        )
        XCTAssertEqual(reminder, ReturnReminder(loanId: "l-1", fireDate: utc("2026-12-23T17:00:00Z")))
        XCTAssertEqual(reminder?.identifier, "loan-reminder-l-1")
    }

    func testMakeSkipsPastDateLenderAndOtherStatuses() {
        let paris = calendar("Europe/Paris")
        let now = utc("2026-12-20T10:00:00Z")

        XCTAssertNil(ReturnReminder.make(for: makeLoan(status: .handedOver), userId: "u-alice", now: utc("2026-12-23T17:00:00Z"), calendar: paris), "Heure du rappel atteinte")
        XCTAssertNil(ReturnReminder.make(for: makeLoan(status: .handedOver), userId: "u-chloe", now: now, calendar: paris), "Prêteur")
        for status in [LoanStatus.requested, .accepted, .refused, .cancelled, .returned] {
            XCTAssertNil(ReturnReminder.make(for: makeLoan(status: status), userId: "u-alice", now: now, calendar: paris), status.rawValue)
        }
    }

    func testAcceptedExtensionMovesTheReminder() {
        // Prolongation acceptée : l'API renvoie endDate = newEndDate.
        let extended = makeLoan(
            status: .handedOver, endDate: "2026-12-31",
            extension: LoanExtension(status: .accepted, newEndDate: LocalDay(string: "2026-12-31")!, requestedAt: utc("2026-12-22T09:00:00Z"))
        )
        let reminder = ReturnReminder.make(for: extended, userId: "u-alice", now: utc("2026-12-22T10:00:00Z"), calendar: calendar("Europe/Paris"))
        XCTAssertEqual(reminder?.fireDate, utc("2026-12-30T17:00:00Z"))
        XCTAssertEqual(reminder?.identifier, "loan-reminder-l-1")
    }
}
