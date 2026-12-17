import Foundation

public enum APIClientError: Error, Equatable {
    /// Réponse d'erreur de l'API : `{ error: { code, message } }`.
    case api(status: Int, code: String, message: String)
    case invalidResponse
}

/// Transport injectable, pour tester le client sans réseau.
public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// Transport réel, par `URLSession`.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request, delegate: nil)
    }
}

/// Client de entraide-api. Authentification factice : en-tête `X-User-Id`.
public struct APIClient: Sendable {
    public let baseURL: URL
    public let userId: String
    private let transport: any HTTPTransport

    public init(baseURL: URL, userId: String, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.userId = userId
        self.transport = transport
    }

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = formatter.date(from: raw) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date ISO 8601 invalide : \(raw)")
            }
            return date
        }
        return decoder
    }()

    public func me() async throws -> User {
        try await get(MeResponse.self, path: "/users/me").user
    }

    public func listItems(category: ItemCategory? = nil) async throws -> [Item] {
        let query = category.map { [URLQueryItem(name: "category", value: $0.rawValue)] } ?? []
        return try await get(ItemsResponse.self, path: "/items", query: query).items
    }

    public func item(id: String) async throws -> ItemDetailResponse {
        try await get(ItemDetailResponse.self, path: "/items/\(id)")
    }

    // MARK: - Utilisateurs

    /// Profil public : utilisateur, note et avis visibles reçus.
    public func user(id: String) async throws -> UserProfileResponse {
        try await get(UserProfileResponse.self, path: "/users/\(id)")
    }

    // MARK: - Prêts

    /// Demande un prêt de l'objet (201).
    public func requestLoan(itemId: String, startDate: LocalDay, endDate: LocalDay, message: String? = nil) async throws -> Loan {
        let body = LoanRequestBody(startDate: startDate, endDate: endDate, message: message)
        return try await post(LoanResponse.self, path: "/items/\(itemId)/loans", body: body).loan
    }

    /// Mes prêts (`lender`) ou mes emprunts (`borrower`), retards d'abord.
    public func loans(role: LoanRole) async throws -> [Loan] {
        let query = [URLQueryItem(name: "role", value: role.rawValue)]
        return try await get(LoansResponse.self, path: "/loans", query: query).loans
    }

    /// Détail d'un prêt : prêt, objet et participants.
    public func loan(id: String) async throws -> LoanDetailResponse {
        try await get(LoanDetailResponse.self, path: "/loans/\(id)")
    }

    /// Prêteur : accepte une demande.
    public func acceptLoan(id: String) async throws -> Loan {
        try await loanAction(id: id, action: "accept")
    }

    /// Prêteur : refuse une demande, avec un motif facultatif.
    public func refuseLoan(id: String, reason: String? = nil) async throws -> Loan {
        try await post(LoanResponse.self, path: "/loans/\(id)/refuse", body: RefuseLoanBody(reason: reason)).loan
    }

    /// Emprunteur : annule une demande ou un prêt accepté.
    public func cancelLoan(id: String) async throws -> Loan {
        try await loanAction(id: id, action: "cancel")
    }

    /// Prêteur : déclare la remise de l'objet.
    public func handOverLoan(id: String) async throws -> Loan {
        try await loanAction(id: id, action: "hand-over")
    }

    /// Prêteur : déclare le retour de l'objet.
    public func returnLoan(id: String) async throws -> Loan {
        try await loanAction(id: id, action: "return")
    }

    /// Emprunteur : demande une prolongation de 7 jours.
    public func requestExtension(loanId: String) async throws -> Loan {
        try await loanAction(id: loanId, action: "extension")
    }

    /// Prêteur : accepte la prolongation.
    public func acceptExtension(loanId: String) async throws -> Loan {
        try await loanAction(id: loanId, action: "extension/accept")
    }

    /// Prêteur : refuse la prolongation.
    public func refuseExtension(loanId: String) async throws -> Loan {
        try await loanAction(id: loanId, action: "extension/refuse")
    }

    // MARK: - Avis

    /// Donne un avis (note de 1 à 5) sur l'autre participant (201).
    public func postReview(loanId: String, rating: Int, comment: String? = nil) async throws -> Review {
        let body = ReviewBody(rating: rating, comment: comment)
        return try await post(ReviewResponse.self, path: "/loans/\(loanId)/reviews", body: body).review
    }

    /// Avis visibles du prêt et avis de l'utilisateur courant.
    public func reviews(loanId: String) async throws -> LoanReviewsResponse {
        try await get(LoanReviewsResponse.self, path: "/loans/\(loanId)/reviews")
    }

    // MARK: - Transport

    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private func loanAction(id: String, action: String) async throws -> Loan {
        try await post(LoanResponse.self, path: "/loans/\(id)/\(action)", body: EmptyBody()).loan
    }

    func get<T: Decodable>(_ type: T.Type, path: String, query: [URLQueryItem] = []) async throws -> T {
        try await send(type, method: "GET", path: path, query: query, body: nil)
    }

    /// POST avec un corps JSON (`{}` pour les actions sans paramètre).
    func post<T: Decodable, Body: Encodable>(_ type: T.Type, path: String, body: Body) async throws -> T {
        let data = try Self.encoder.encode(body)
        return try await send(type, method: "POST", path: path, query: [], body: data)
    }

    private func send<T: Decodable>(_ type: T.Type, method: String, path: String, query: [URLQueryItem], body: Data?) async throws -> T {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIClientError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(userId, forHTTPHeaderField: "X-User-Id")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let errorBody = try? Self.decoder.decode(APIErrorBody.self, from: data) {
                throw APIClientError.api(status: http.statusCode, code: errorBody.error.code, message: errorBody.error.message)
            }
            throw APIClientError.invalidResponse
        }
        return try Self.decoder.decode(T.self, from: data)
    }
}
