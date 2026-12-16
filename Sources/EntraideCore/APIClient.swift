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

    func get<T: Decodable>(_ type: T.Type, path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIClientError.invalidResponse }

        var request = URLRequest(url: url)
        request.setValue(userId, forHTTPHeaderField: "X-User-Id")

        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let body = try? Self.decoder.decode(APIErrorBody.self, from: data) {
                throw APIClientError.api(status: http.statusCode, code: body.error.code, message: body.error.message)
            }
            throw APIClientError.invalidResponse
        }
        return try Self.decoder.decode(T.self, from: data)
    }
}
