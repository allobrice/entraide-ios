import Foundation
import XCTest
@testable import EntraideCore

/// Prêts et avis (contrat openapi 0.2.0), avec le `StubTransport` de `APIClientTests.swift`.
final class LoansTests: XCTestCase {
    let baseURL = URL(string: "http://localhost:3000")!

    // MARK: - Fixtures

    static let loanWithExtensionJSON = """
    {"id":"l-1","itemId":"i-tente","lenderId":"u-chloe","borrowerId":"u-alice",\
    "startDate":"2026-12-18","endDate":"2026-12-24","message":"Pour le week-end.","refusalReason":null,\
    "status":"handed_over","overdue":true,\
    "extension":{"status":"requested","newEndDate":"2026-12-31","requestedAt":"2026-12-23T10:15:00.000Z"},\
    "createdAt":"2026-12-17T08:30:00.000Z","handedOverAt":"2026-12-18T09:00:00.000Z","returnedAt":null}
    """

    static let requestedLoanJSON = """
    {"id":"l-2","itemId":"i-tente","lenderId":"u-chloe","borrowerId":"u-alice",\
    "startDate":"2026-12-20","endDate":"2026-12-22","message":null,"refusalReason":null,\
    "status":"requested","overdue":false,"extension":null,\
    "createdAt":"2026-12-17T09:00:00.000Z","handedOverAt":null,"returnedAt":null}
    """

    static let reviewJSON = """
    {"id":"r-1","loanId":"l-1","authorId":"u-alice","targetId":"u-chloe","rating":5,\
    "comment":"Tente impeccable.","createdAt":"2026-12-26T18:00:00.000Z"}
    """

    static let itemJSON = """
    {"id":"i-tente","ownerId":"u-chloe","title":"Tente 4 places","description":"Double toit.",\
    "category":"leisure","createdAt":"2026-11-12T08:45:00.000Z"}
    """

    static let chloeJSON = #"{"id":"u-chloe","displayName":"Chloé","neighborhood":"Croix-Rousse"}"#
    static let aliceJSON = #"{"id":"u-alice","displayName":"Alice","neighborhood":"Croix-Rousse"}"#

    func iso(_ raw: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: raw)!
    }

    func day(_ raw: String) -> LocalDay {
        LocalDay(string: raw)!
    }

    func jsonBody(_ request: URLRequest?) throws -> NSDictionary {
        let data = try XCTUnwrap(request?.httpBody, "Corps de requête attendu")
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    func assertPost(_ request: URLRequest?, path: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(request?.httpMethod, "POST", file: file, line: line)
        XCTAssertEqual(request?.url?.path, path, file: file, line: line)
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-User-Id"), "u-alice", file: file, line: line)
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Content-Type"), "application/json", file: file, line: line)
    }

    // MARK: - LocalDay

    func testLocalDayParsesFormatsAndRejectsInvalidDates() throws {
        let value = try XCTUnwrap(LocalDay(string: "2026-03-05"))
        XCTAssertEqual(value.year, 2026)
        XCTAssertEqual(value.month, 3)
        XCTAssertEqual(value.day, 5)
        XCTAssertEqual(value.description, "2026-03-05")

        XCTAssertNil(LocalDay(string: "2026-02-30"))
        XCTAssertNil(LocalDay(string: "2026-3-05"))
        XCTAssertNil(LocalDay(string: "2026-12-17T08:30:00Z"))
        XCTAssertNil(LocalDay(string: ""))

        XCTAssertEqual(day("2026-12-28").adding(days: 7), day("2027-01-04"))
        XCTAssertLessThan(day("2026-12-31"), day("2027-01-01"))
        XCTAssertEqual(LocalDay(date: iso("2026-12-17T23:59:59.000Z")), day("2026-12-17"))
    }

    func testLocalDayRoundTripsThroughJSON() throws {
        let data = try APIClient.encoder.encode(["d": day("2026-12-20")])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"d":"2026-12-20"}"#)
        let decoded = try APIClient.decoder.decode([String: LocalDay].self, from: data)
        XCTAssertEqual(decoded["d"], day("2026-12-20"))
    }

    // MARK: - Décodage

    func testLoanDetailDecodesFullLoanWithExtension() async throws {
        let transport = StubTransport(body: """
        {"loan":\(Self.loanWithExtensionJSON),"item":\(Self.itemJSON),"lender":\(Self.chloeJSON),"borrower":\(Self.aliceJSON)}
        """)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let detail = try await client.loan(id: "l-1")

        XCTAssertEqual(transport.lastRequest?.httpMethod, "GET")
        XCTAssertEqual(transport.lastRequest?.url?.path, "/loans/l-1")
        XCTAssertEqual(detail.loan, Loan(
            id: "l-1", itemId: "i-tente", lenderId: "u-chloe", borrowerId: "u-alice",
            startDate: day("2026-12-18"), endDate: day("2026-12-24"),
            message: "Pour le week-end.", refusalReason: nil,
            status: .handedOver, overdue: true,
            extension: LoanExtension(status: .requested, newEndDate: day("2026-12-31"), requestedAt: iso("2026-12-23T10:15:00.000Z")),
            createdAt: iso("2026-12-17T08:30:00.000Z"),
            handedOverAt: iso("2026-12-18T09:00:00.000Z"), returnedAt: nil
        ))
        XCTAssertEqual(detail.item.id, "i-tente")
        XCTAssertEqual(detail.lender.id, "u-chloe")
        XCTAssertEqual(detail.borrower.id, "u-alice")
    }

    func testLoansSendsRoleAndDecodesLoanWithoutExtension() async throws {
        let transport = StubTransport(body: #"{"loans":["# + Self.requestedLoanJSON + "]}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let loans = try await client.loans(role: .borrower)

        XCTAssertEqual(transport.lastRequest?.httpMethod, "GET")
        XCTAssertEqual(transport.lastRequest?.url?.path, "/loans")
        XCTAssertEqual(transport.lastRequest?.url?.query, "role=borrower")
        XCTAssertEqual(transport.lastRequest?.value(forHTTPHeaderField: "X-User-Id"), "u-alice")
        let loan = try XCTUnwrap(loans.first)
        XCTAssertEqual(loan.status, .requested)
        XCTAssertNil(loan.extension)
        XCTAssertNil(loan.message)
        XCTAssertNil(loan.handedOverAt)
        XCTAssertEqual(loan.startDate, day("2026-12-20"))
        XCTAssertFalse(loan.overdue)
    }

    func testItemDetailDecodesOwnerRating() async throws {
        let transport = StubTransport(body: """
        {"item":\(Self.itemJSON),"owner":\(Self.chloeJSON),"ownerRating":{"average":4.5,"count":2}}
        """)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let detail = try await client.item(id: "i-tente")

        XCTAssertEqual(detail.ownerRating, Rating(average: 4.5, count: 2))
    }

    func testUserProfileDecodesRatingWithoutAverage() async throws {
        let transport = StubTransport(body: """
        {"user":\(Self.chloeJSON),"rating":{"average":null,"count":0},"reviews":[]}
        """)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let profile = try await client.user(id: "u-chloe")

        XCTAssertEqual(transport.lastRequest?.httpMethod, "GET")
        XCTAssertEqual(transport.lastRequest?.url?.path, "/users/u-chloe")
        XCTAssertEqual(profile.user.displayName, "Chloé")
        XCTAssertEqual(profile.rating, Rating(average: nil, count: 0))
        XCTAssertTrue(profile.reviews.isEmpty)
    }

    func testLoanReviewsDecodesVisibleReviewsAndNullMine() async throws {
        let transport = StubTransport(body: #"{"reviews":["# + Self.reviewJSON + #"],"mine":null}"#)
        let client = APIClient(baseURL: baseURL, userId: "u-chloe", transport: transport)

        let response = try await client.reviews(loanId: "l-1")

        XCTAssertEqual(transport.lastRequest?.httpMethod, "GET")
        XCTAssertEqual(transport.lastRequest?.url?.path, "/loans/l-1/reviews")
        XCTAssertEqual(response.reviews, [Review(
            id: "r-1", loanId: "l-1", authorId: "u-alice", targetId: "u-chloe",
            rating: 5, comment: "Tente impeccable.", createdAt: iso("2026-12-26T18:00:00.000Z")
        )])
        XCTAssertNil(response.mine)
    }

    // MARK: - Requêtes

    func testRequestLoanPostsDatesAndMessage() async throws {
        let transport = StubTransport(status: 201, body: #"{"loan":"# + Self.requestedLoanJSON + "}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let loan = try await client.requestLoan(itemId: "i-tente", startDate: day("2026-12-20"), endDate: day("2026-12-22"), message: "Merci !")

        assertPost(transport.lastRequest, path: "/items/i-tente/loans")
        XCTAssertEqual(try jsonBody(transport.lastRequest), ["startDate": "2026-12-20", "endDate": "2026-12-22", "message": "Merci !"])
        XCTAssertEqual(loan.id, "l-2")
    }

    func testRequestLoanWithoutMessageOmitsIt() async throws {
        let transport = StubTransport(status: 201, body: #"{"loan":"# + Self.requestedLoanJSON + "}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        _ = try await client.requestLoan(itemId: "i-tente", startDate: day("2026-12-20"), endDate: day("2026-12-22"))

        XCTAssertEqual(try jsonBody(transport.lastRequest), ["startDate": "2026-12-20", "endDate": "2026-12-22"])
    }

    func testLoanActionsPostEmptyBodyOnTheirPath() async throws {
        let transport = StubTransport(body: #"{"loan":"# + Self.requestedLoanJSON + "}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let actions: [(path: String, call: (APIClient) async throws -> Loan)] = [
            ("/loans/l-2/accept", { try await $0.acceptLoan(id: "l-2") }),
            ("/loans/l-2/cancel", { try await $0.cancelLoan(id: "l-2") }),
            ("/loans/l-2/hand-over", { try await $0.handOverLoan(id: "l-2") }),
            ("/loans/l-2/return", { try await $0.returnLoan(id: "l-2") }),
            ("/loans/l-2/extension", { try await $0.requestExtension(loanId: "l-2") }),
            ("/loans/l-2/extension/accept", { try await $0.acceptExtension(loanId: "l-2") }),
            ("/loans/l-2/extension/refuse", { try await $0.refuseExtension(loanId: "l-2") }),
        ]

        for action in actions {
            let loan = try await action.call(client)
            assertPost(transport.lastRequest, path: action.path)
            XCTAssertEqual(try jsonBody(transport.lastRequest), [:], action.path)
            XCTAssertEqual(loan.id, "l-2", action.path)
        }
    }

    func testRefuseLoanSendsReasonWhenGiven() async throws {
        let transport = StubTransport(body: #"{"loan":"# + Self.requestedLoanJSON + "}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        _ = try await client.refuseLoan(id: "l-2", reason: "Déjà prêtée ce jour-là.")
        assertPost(transport.lastRequest, path: "/loans/l-2/refuse")
        XCTAssertEqual(try jsonBody(transport.lastRequest), ["reason": "Déjà prêtée ce jour-là."])

        _ = try await client.refuseLoan(id: "l-2")
        XCTAssertEqual(try jsonBody(transport.lastRequest), [:])
    }

    func testPostReviewSendsRatingAndComment() async throws {
        let transport = StubTransport(status: 201, body: #"{"review":"# + Self.reviewJSON + "}")
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let review = try await client.postReview(loanId: "l-1", rating: 5, comment: "Tente impeccable.")

        assertPost(transport.lastRequest, path: "/loans/l-1/reviews")
        XCTAssertEqual(try jsonBody(transport.lastRequest), ["rating": 5, "comment": "Tente impeccable."])
        XCTAssertEqual(review.rating, 5)
        XCTAssertEqual(review.targetId, "u-chloe")
    }

    // MARK: - Erreurs

    func testConflictErrorIsMapped() async {
        let transport = StubTransport(status: 409, body: #"{"error":{"code":"CONFLICT","message":"Ces dates chevauchent un prêt."}}"#)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        do {
            _ = try await client.requestLoan(itemId: "i-tente", startDate: day("2026-12-20"), endDate: day("2026-12-22"))
            XCTFail("Une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? APIClientError, .api(status: 409, code: "CONFLICT", message: "Ces dates chevauchent un prêt."))
        }
    }

    func testInvalidStateErrorIsMapped() async {
        let transport = StubTransport(status: 409, body: #"{"error":{"code":"INVALID_STATE","message":"Prolongation déjà demandée."}}"#)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        do {
            _ = try await client.requestExtension(loanId: "l-1")
            XCTFail("Une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? APIClientError, .api(status: 409, code: "INVALID_STATE", message: "Prolongation déjà demandée."))
        }
    }
}
