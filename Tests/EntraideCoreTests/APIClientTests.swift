import Foundation
import XCTest
@testable import EntraideCore

/// Transport factice : renvoie une réponse fixe et garde la dernière requête.
final class StubTransport: HTTPTransport, @unchecked Sendable {
    let status: Int
    let body: String
    private(set) var lastRequest: URLRequest?

    init(status: Int = 200, body: String) {
        self.status = status
        self.body = body
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

final class APIClientTests: XCTestCase {
    let baseURL = URL(string: "http://localhost:3000")!

    func testListItemsSendsUserHeaderAndDecodesDates() async throws {
        let transport = StubTransport(body: """
        {"items":[{"id":"i-tente","ownerId":"u-chloe","title":"Tente 4 places","description":"Double toit.","category":"leisure","createdAt":"2026-11-12T08:45:00.000Z"}]}
        """)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        let items = try await client.listItems(category: .leisure)

        XCTAssertEqual(items.map(\.id), ["i-tente"])
        XCTAssertEqual(items.first?.category, .leisure)
        XCTAssertEqual(transport.lastRequest?.value(forHTTPHeaderField: "X-User-Id"), "u-alice")
        XCTAssertEqual(transport.lastRequest?.url?.query, "category=leisure")
    }

    func testAPIErrorIsMapped() async {
        let transport = StubTransport(status: 404, body: #"{"error":{"code":"NOT_FOUND","message":"Objet introuvable."}}"#)
        let client = APIClient(baseURL: baseURL, userId: "u-alice", transport: transport)

        do {
            _ = try await client.item(id: "i-inconnu")
            XCTFail("Une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? APIClientError, .api(status: 404, code: "NOT_FOUND", message: "Objet introuvable."))
        }
    }
}
