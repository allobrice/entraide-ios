import EntraideCore
import SwiftUI

@main
struct EntraideApp: App {
    /// Configuration de développement : API locale, utilisateur factice.
    private let client = APIClient(baseURL: URL(string: "http://localhost:3000")!, userId: "u-alice")
    private let reminders = ReturnReminderScheduler()

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    CatalogView(client: client)
                }
                .tabItem { Label("Objets", systemImage: "shippingbox") }

                NavigationStack {
                    MyLoansView(client: client)
                }
                .tabItem { Label("Prêts", systemImage: "arrow.left.arrow.right") }
            }
            .task { await prepareReminders() }
        }
    }

    /// Autorisation des notifications, puis rappels de retour alignés sur les emprunts en cours.
    private func prepareReminders() async {
        await reminders.requestAuthorization()
        guard let loans = try? await client.loans(role: .borrower) else { return }
        let items = (try? await client.listItems()) ?? []
        let titles = Dictionary(items.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        await reminders.sync(borrowedLoans: loans, itemTitles: titles, userId: client.userId)
    }
}
