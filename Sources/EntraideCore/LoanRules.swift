import Foundation

/// Action qu'un participant peut faire sur un prêt.
public enum LoanAction: String, CaseIterable, Sendable {
    case accept
    case refuse
    case cancel
    case handOver
    case markReturned
    case requestExtension
    case acceptExtension
    case refuseExtension

    /// Libellé du bouton.
    public var label: String {
        switch self {
        case .accept: "Accepter la demande"
        case .refuse: "Refuser la demande"
        case .cancel: "Annuler"
        case .handOver: "J'ai remis l'objet"
        case .markReturned: "L'objet m'a été rendu"
        case .requestExtension: "Demander 7 jours de plus"
        case .acceptExtension: "Accepter la prolongation"
        case .refuseExtension: "Refuser la prolongation"
        }
    }
}

/// Règles du contrat Prêts et avis (décision #2), pour n'afficher que les actions permises.
/// L'API reste juge : ces règles n'évitent que des boutons inutiles.
public enum LoanRules {
    /// Écart maximal entre le début et le retour d'un prêt.
    public static let maxLoanDays = 14
    /// Délai pour donner un avis après le retour.
    public static let reviewWindowDays = 14
    /// Longueur maximale d'un commentaire d'avis.
    public static let maxCommentLength = 500

    /// Message d'erreur pour une demande de prêt, `nil` si les dates sont valables.
    /// `today` : aujourd'hui en UTC, comme l'API.
    public static func requestError(startDate: LocalDay, endDate: LocalDay, today: LocalDay) -> String? {
        if startDate < today { return "Le prêt ne peut pas commencer dans le passé." }
        if endDate < startDate { return "Le retour doit être le jour du début ou après." }
        if startDate.days(until: endDate) > maxLoanDays { return "Un prêt dure \(maxLoanDays) jours au plus." }
        return nil
    }

    /// Actions permises à `userId` sur `loan`, dans l'ordre d'affichage.
    public static func actions(for loan: Loan, userId: String, today: LocalDay) -> [LoanAction] {
        let isLender = loan.lenderId == userId
        let isBorrower = loan.borrowerId == userId
        var actions: [LoanAction] = []

        switch loan.status {
        case .requested:
            if isLender { actions += [.accept, .refuse] }
            if isBorrower { actions.append(.cancel) }
        case .accepted:
            if isLender, today >= loan.startDate { actions.append(.handOver) }
            if isBorrower { actions.append(.cancel) }
        case .handedOver:
            if isLender {
                actions.append(.markReturned)
                if loan.extension?.status == .requested { actions += [.acceptExtension, .refuseExtension] }
            }
            if isBorrower, loan.extension == nil, today <= loan.endDate { actions.append(.requestExtension) }
        case .refused, .cancelled, .returned:
            break
        }
        return actions
    }

    /// Vrai si `userId` peut encore donner son avis sur ce prêt.
    public static func canReview(loan: Loan, userId: String, mine: Review?, now: Date) -> Bool {
        guard loan.status == .returned, mine == nil,
              loan.lenderId == userId || loan.borrowerId == userId,
              let returnedAt = loan.returnedAt
        else { return false }
        return now <= returnedAt.addingTimeInterval(TimeInterval(reviewWindowDays * 24 * 60 * 60))
    }

    /// Longueur d'un commentaire au sens de l'API (unités UTF-16, comme `String.length` en JavaScript).
    public static func commentLength(_ comment: String) -> Int {
        comment.utf16.count
    }
}
