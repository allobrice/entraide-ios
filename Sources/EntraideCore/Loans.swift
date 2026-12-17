import Foundation

/// Types des prêts et des avis, repris de `openapi.yaml` 0.2.0 (repo allobrice/entraide-api).

public enum LoanStatus: String, Codable, CaseIterable, Sendable {
    case requested
    case accepted
    case refused
    case cancelled
    case handedOver = "handed_over"
    case returned

    /// Libellé affiché dans l'interface.
    public var label: String {
        switch self {
        case .requested: "Demandé"
        case .accepted: "Accepté"
        case .refused: "Refusé"
        case .cancelled: "Annulé"
        case .handedOver: "Remis"
        case .returned: "Rendu"
        }
    }
}

/// Rôle de l'utilisateur courant dans `GET /loans?role=`.
public enum LoanRole: String, Codable, CaseIterable, Sendable {
    case lender, borrower
}

/// Prolongation d'un prêt (une seule par prêt).
public struct LoanExtension: Codable, Equatable, Sendable {
    public enum Status: String, Codable, CaseIterable, Sendable {
        case requested, accepted, refused
    }

    public let status: Status
    /// `YYYY-MM-DD` : endDate + 7 jours.
    public let newEndDate: LocalDay
    /// ISO 8601 UTC.
    public let requestedAt: Date

    public init(status: Status, newEndDate: LocalDay, requestedAt: Date) {
        self.status = status
        self.newEndDate = newEndDate
        self.requestedAt = requestedAt
    }
}

public struct Loan: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let itemId: String
    public let lenderId: String
    public let borrowerId: String
    public let startDate: LocalDay
    /// Inclut la prolongation acceptée.
    public let endDate: LocalDay
    public let message: String?
    public let refusalReason: String?
    public let status: LoanStatus
    /// Calculé par l'API : `handedOver` et endDate < aujourd'hui (UTC).
    public let overdue: Bool
    public let `extension`: LoanExtension?
    /// ISO 8601 UTC.
    public let createdAt: Date
    public let handedOverAt: Date?
    public let returnedAt: Date?

    public init(
        id: String,
        itemId: String,
        lenderId: String,
        borrowerId: String,
        startDate: LocalDay,
        endDate: LocalDay,
        message: String?,
        refusalReason: String?,
        status: LoanStatus,
        overdue: Bool,
        `extension`: LoanExtension?,
        createdAt: Date,
        handedOverAt: Date?,
        returnedAt: Date?
    ) {
        self.id = id
        self.itemId = itemId
        self.lenderId = lenderId
        self.borrowerId = borrowerId
        self.startDate = startDate
        self.endDate = endDate
        self.message = message
        self.refusalReason = refusalReason
        self.status = status
        self.overdue = overdue
        self.`extension` = `extension`
        self.createdAt = createdAt
        self.handedOverAt = handedOverAt
        self.returnedAt = returnedAt
    }
}

public struct Review: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let loanId: String
    public let authorId: String
    public let targetId: String
    /// Entier de 1 à 5.
    public let rating: Int
    /// 500 caractères au plus.
    public let comment: String?
    /// ISO 8601 UTC.
    public let createdAt: Date

    public init(id: String, loanId: String, authorId: String, targetId: String, rating: Int, comment: String?, createdAt: Date) {
        self.id = id
        self.loanId = loanId
        self.authorId = authorId
        self.targetId = targetId
        self.rating = rating
        self.comment = comment
        self.createdAt = createdAt
    }
}

/// Note d'un utilisateur, calculée sur ses avis visibles.
public struct Rating: Codable, Equatable, Sendable {
    /// Arrondie au dixième ; `nil` sans avis visible.
    public let average: Double?
    public let count: Int

    public init(average: Double?, count: Int) {
        self.average = average
        self.count = count
    }
}

/// Réponses enveloppées de l'API.
public struct LoanResponse: Codable, Equatable, Sendable { public let loan: Loan }
public struct LoansResponse: Codable, Equatable, Sendable { public let loans: [Loan] }
public struct LoanDetailResponse: Codable, Equatable, Sendable {
    public let loan: Loan
    public let item: Item
    public let lender: User
    public let borrower: User
}
public struct ReviewResponse: Codable, Equatable, Sendable { public let review: Review }
public struct LoanReviewsResponse: Codable, Equatable, Sendable {
    /// Avis visibles du prêt.
    public let reviews: [Review]
    /// Avis de l'utilisateur courant, visible ou non.
    public let mine: Review?
}
public struct UserProfileResponse: Codable, Equatable, Sendable {
    public let user: User
    public let rating: Rating
    /// Avis visibles reçus.
    public let reviews: [Review]
}

/// Corps des requêtes.
struct LoanRequestBody: Encodable, Sendable {
    let startDate: LocalDay
    let endDate: LocalDay
    let message: String?
}
struct RefuseLoanBody: Encodable, Sendable { let reason: String? }
struct ReviewBody: Encodable, Sendable {
    let rating: Int
    let comment: String?
}
struct EmptyBody: Encodable, Sendable {}
