import EntraideCore
import SwiftUI

/// Petits éléments partagés par les écrans de prêt et d'avis.

/// Message d'erreur affiché à l'utilisateur.
func userMessage(for error: Error) -> String {
    switch error as? APIClientError {
    case .api(_, "CONFLICT", _):
        "Ces dates sont déjà prises pour cet objet."
    case .api(_, "FORBIDDEN", _):
        "Cette action ne vous est pas permise."
    case .api(_, _, let message):
        message
    case .invalidResponse:
        "Réponse inattendue du serveur."
    case nil:
        error.localizedDescription
    }
}

extension LocalDay {
    /// Ex. « 24 déc. 2026 », dans la langue de l'appareil.
    var displayText: String {
        guard let midnight = self.date(in: .current) else { return description }
        return midnight.formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// Jour choisi dans un `DatePicker` (fuseau de l'appareil).
    init(pickerDate: Date) {
        self.init(date: pickerDate, timeZone: .current)
    }
}

extension LoanExtension.Status {
    var label: String {
        switch self {
        case .requested: "Demandée"
        case .accepted: "Acceptée"
        case .refused: "Refusée"
        }
    }
}

extension LoanAction {
    var isDestructive: Bool {
        switch self {
        case .refuse, .cancel, .refuseExtension: true
        default: false
        }
    }
}

/// Statut d'un prêt, ou « En retard » en rouge.
struct LoanStatusBadge: View {
    let loan: Loan

    var body: some View {
        if loan.overdue {
            Text("En retard")
                .font(.caption.bold())
                .foregroundStyle(.red)
        } else {
            Text(loan.status.label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Note moyenne et nombre d'avis.
struct RatingLabel: View {
    let rating: Rating

    var body: some View {
        Group {
            if let average = rating.average {
                Label("\(average.formatted(.number.precision(.fractionLength(1)))) sur 5 · \(rating.count) avis", systemImage: "star.fill")
            } else {
                Text("Pas encore d'avis")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

/// Note en étoiles.
struct Stars: View {
    let rating: Int

    var body: some View {
        Text(String(repeating: "★", count: rating) + String(repeating: "☆", count: max(0, 5 - rating)))
            .foregroundStyle(.orange)
            .accessibilityLabel("\(rating) sur 5")
    }
}

/// Un avis : note, commentaire, date.
struct ReviewRow: View {
    let review: Review

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Stars(rating: review.rating)
            if let comment = review.comment {
                Text(comment)
            }
            Text(review.createdAt.formatted(date: .abbreviated, time: .omitted))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
