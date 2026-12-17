import EntraideCore
import Foundation
import UserNotifications

/// Rappel de retour par notification locale : la veille de `endDate` à 18 h heure locale,
/// pour l'emprunteur d'un prêt remis. Le calcul est dans `ReturnReminder` (EntraideCore, testé).
///
/// Sans état : les rappels programmés sont ceux de `UNUserNotificationCenter`, identifiés
/// par `loan-reminder-<id>`. Les reprogrammer remplace l'ancien rappel.
struct ReturnReminderScheduler: Sendable {
    func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Après l'affichage ou une action sur un prêt : programme, reprogramme ou retire son rappel.
    func update(for loan: Loan, itemTitle: String?, userId: String) async {
        if let reminder = ReturnReminder.make(for: loan, userId: userId, now: .now, calendar: .current) {
            await schedule(reminder, itemTitle: itemTitle)
        } else {
            UNUserNotificationCenter.current()
                .removePendingNotificationRequests(withIdentifiers: [ReturnReminder.identifier(loanId: loan.id)])
        }
    }

    /// À l'affichage des emprunts : aligne tous les rappels sur la liste à jour
    /// (retire ceux des prêts rendus ou annulés, reprogramme ceux dont endDate a changé).
    func sync(borrowedLoans: [Loan], itemTitles: [String: String], userId: String) async {
        let center = UNUserNotificationCenter.current()
        let reminders = borrowedLoans.compactMap {
            ReturnReminder.make(for: $0, userId: userId, now: .now, calendar: .current)
        }
        let wanted = Set(reminders.map(\.identifier))
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let stale = pending.filter { $0.hasPrefix(ReturnReminder.identifierPrefix) && !wanted.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        for reminder in reminders {
            let itemId = borrowedLoans.first { $0.id == reminder.loanId }?.itemId
            await schedule(reminder, itemTitle: itemId.flatMap { itemTitles[$0] })
        }
    }

    private func schedule(_ reminder: ReturnReminder, itemTitle: String?) async {
        let content = UNMutableNotificationContent()
        content.title = "Retour prévu demain"
        content.body = itemTitle.map { "Pensez à rendre « \($0) » demain." } ?? "Pensez à rendre l'objet emprunté demain."
        content.sound = .default

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
