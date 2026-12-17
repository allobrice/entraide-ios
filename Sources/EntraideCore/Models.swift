import Foundation

/// Types repris de `openapi.yaml` (repo allobrice/entraide-api). À tenir alignés sur le contrat.
public struct User: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let displayName: String
    public let neighborhood: String

    public init(id: String, displayName: String, neighborhood: String) {
        self.id = id
        self.displayName = displayName
        self.neighborhood = neighborhood
    }
}

public enum ItemCategory: String, Codable, CaseIterable, Sendable {
    case tools, garden, kitchen, leisure, kids

    /// Libellé affiché dans l'interface.
    public var label: String {
        switch self {
        case .tools: "Bricolage"
        case .garden: "Jardin"
        case .kitchen: "Cuisine"
        case .leisure: "Loisirs"
        case .kids: "Enfants"
        }
    }
}

public struct Item: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let ownerId: String
    public let title: String
    public let description: String
    public let category: ItemCategory
    /// ISO 8601 UTC.
    public let createdAt: Date

    public init(id: String, ownerId: String, title: String, description: String, category: ItemCategory, createdAt: Date) {
        self.id = id
        self.ownerId = ownerId
        self.title = title
        self.description = description
        self.category = category
        self.createdAt = createdAt
    }
}

/// Réponses enveloppées de l'API.
public struct ItemsResponse: Codable, Sendable { public let items: [Item] }
public struct ItemDetailResponse: Codable, Sendable {
    public let item: Item
    public let owner: User
    /// Note du propriétaire (contrat 0.2.0).
    public let ownerRating: Rating
}
public struct MeResponse: Codable, Sendable { public let user: User }

public struct APIErrorBody: Codable, Sendable {
    public struct Detail: Codable, Sendable {
        public let code: String
        public let message: String
    }
    public let error: Detail
}
