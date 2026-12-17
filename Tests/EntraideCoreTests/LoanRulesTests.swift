import Foundation
import XCTest
@testable import EntraideCore

final class LoanRulesTests: XCTestCase {
    let today = LocalDay(string: "2026-12-20")!

    func day(_ raw: String) -> LocalDay { LocalDay(string: raw)! }

    // MARK: - Demande

    func testRequestDates() {
        XCTAssertNil(LoanRules.requestError(startDate: day("2026-12-20"), endDate: day("2026-12-20"), today: today))
        XCTAssertNil(LoanRules.requestError(startDate: day("2026-12-20"), endDate: day("2027-01-03"), today: today), "14 jours d'écart")
        XCTAssertNotNil(LoanRules.requestError(startDate: day("2026-12-19"), endDate: day("2026-12-22"), today: today), "Début passé")
        XCTAssertNotNil(LoanRules.requestError(startDate: day("2026-12-22"), endDate: day("2026-12-21"), today: today), "Retour avant le début")
        XCTAssertNotNil(LoanRules.requestError(startDate: day("2026-12-20"), endDate: day("2027-01-04"), today: today), "15 jours d'écart")
    }

    func testLocalDayHelpers() {
        XCTAssertEqual(day("2026-12-20").days(until: day("2027-01-03")), 14)
        XCTAssertEqual(day("2026-12-20").days(until: day("2026-12-19")), -1)
        // 23 h 30 à New York le 20 décembre = 21 décembre en UTC.
        let evening = ISO8601DateFormatter().date(from: "2026-12-21T04:30:00Z")!
        XCTAssertEqual(LocalDay(date: evening, timeZone: TimeZone(identifier: "America/New_York")!), day("2026-12-20"))
        XCTAssertEqual(LocalDay(date: evening), day("2026-12-21"))
        XCTAssertEqual(day("2026-12-20").date(in: TimeZone(identifier: "Europe/Paris")!), ISO8601DateFormatter().date(from: "2026-12-19T23:00:00Z"))
    }

    // MARK: - Actions

    func testRequestedLoan() {
        let loan = makeLoan(status: .requested)
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-chloe", today: today), [.accept, .refuse])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-alice", today: today), [.cancel])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-bruno", today: today), [])
    }

    func testAcceptedLoanHandOverFromStartDate() {
        let loan = makeLoan(status: .accepted, startDate: "2026-12-21", endDate: "2026-12-24")
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-chloe", today: day("2026-12-20")), [])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-chloe", today: day("2026-12-21")), [.handOver])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-alice", today: today), [.cancel])
    }

    func testHandedOverLoanAndExtension() {
        let loan = makeLoan(status: .handedOver, endDate: "2026-12-24")
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-chloe", today: today), [.markReturned])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-alice", today: day("2026-12-24")), [.requestExtension])
        XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-alice", today: day("2026-12-25")), [], "Après endDate")

        let requested = makeLoan(
            status: .handedOver,
            extension: LoanExtension(status: .requested, newEndDate: day("2026-12-31"), requestedAt: Date(timeIntervalSince1970: 0))
        )
        XCTAssertEqual(LoanRules.actions(for: requested, userId: "u-chloe", today: today), [.markReturned, .acceptExtension, .refuseExtension])
        XCTAssertEqual(LoanRules.actions(for: requested, userId: "u-alice", today: today), [], "Une seule prolongation")

        let refused = makeLoan(
            status: .handedOver,
            extension: LoanExtension(status: .refused, newEndDate: day("2026-12-31"), requestedAt: Date(timeIntervalSince1970: 0))
        )
        XCTAssertEqual(LoanRules.actions(for: refused, userId: "u-chloe", today: today), [.markReturned])
        XCTAssertEqual(LoanRules.actions(for: refused, userId: "u-alice", today: today), [])
    }

    func testFinishedLoansHaveNoAction() {
        for status in [LoanStatus.refused, .cancelled, .returned] {
            let loan = makeLoan(status: status)
            XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-chloe", today: today), [], status.rawValue)
            XCTAssertEqual(LoanRules.actions(for: loan, userId: "u-alice", today: today), [], status.rawValue)
        }
    }

    // MARK: - Avis

    func testCanReviewWithinFourteenDaysOnce() {
        let returnedAt = utc("2026-12-24T18:00:00Z")
        let loan = makeLoan(status: .returned, returnedAt: returnedAt)
        let review = Review(id: "r-1", loanId: "l-1", authorId: "u-alice", targetId: "u-chloe", rating: 4, comment: nil, createdAt: returnedAt)

        XCTAssertTrue(LoanRules.canReview(loan: loan, userId: "u-alice", mine: nil, now: utc("2026-12-25T09:00:00Z")))
        XCTAssertTrue(LoanRules.canReview(loan: loan, userId: "u-chloe", mine: nil, now: utc("2027-01-07T18:00:00Z")), "Dernier instant")
        XCTAssertFalse(LoanRules.canReview(loan: loan, userId: "u-chloe", mine: nil, now: utc("2027-01-07T18:00:01Z")), "Délai dépassé")
        XCTAssertFalse(LoanRules.canReview(loan: loan, userId: "u-alice", mine: review, now: utc("2026-12-25T09:00:00Z")), "Avis déjà donné")
        XCTAssertFalse(LoanRules.canReview(loan: loan, userId: "u-bruno", mine: nil, now: utc("2026-12-25T09:00:00Z")), "Pas participant")
        XCTAssertFalse(LoanRules.canReview(loan: makeLoan(status: .handedOver), userId: "u-alice", mine: nil, now: utc("2026-12-25T09:00:00Z")), "Pas rendu")
    }

    func testCommentLengthCountsUTF16Units() {
        XCTAssertEqual(LoanRules.commentLength("Merci"), 5)
        XCTAssertEqual(LoanRules.commentLength("👍"), 2)
    }
}
