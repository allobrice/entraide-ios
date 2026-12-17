import Foundation

/// Rappel de retour : notification locale pour l'emprunteur, la veille de `endDate`
/// à 18 h heure locale, tant que l'objet est remis (`handedOver`).
public struct ReturnReminder: Equatable, Sendable {
    public static let identifierPrefix = "loan-reminder-"
    /// Heure locale du rappel.
    public static let hour = 18

    public let loanId: String
    public let fireDate: Date

    public init(loanId: String, fireDate: Date) {
        self.loanId = loanId
        self.fireDate = fireDate
    }

    /// Identifiant stable de la notification d'un prêt : la reprogrammer la remplace.
    public var identifier: String { Self.identifier(loanId: loanId) }

    public static func identifier(loanId: String) -> String {
        identifierPrefix + loanId
    }

    /// Veille de `endDate` à 18:00, dans le fuseau de `calendar` (en pratique `Calendar.current`).
    /// Le jour est compté en grégorien, quel que soit le calendrier de l'utilisateur.
    public static func fireDate(endDate: LocalDay, calendar: Calendar) -> Date? {
        let eve = endDate.adding(days: -1)
        let components = DateComponents(year: eve.year, month: eve.month, day: eve.day, hour: hour)
        return LocalDay.gregorianCalendar(in: calendar.timeZone).date(from: components)
    }

    /// Rappel à programmer pour ce prêt, ou `nil` s'il ne faut pas de rappel :
    /// `userId` n'est pas l'emprunteur, l'objet n'est pas remis, ou l'heure est passée.
    public static func make(for loan: Loan, userId: String, now: Date, calendar: Calendar) -> ReturnReminder? {
        guard loan.status == .handedOver, loan.borrowerId == userId,
              let date = fireDate(endDate: loan.endDate, calendar: calendar), date > now
        else { return nil }
        return ReturnReminder(loanId: loan.id, fireDate: date)
    }
}
