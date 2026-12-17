import EntraideCore
import SwiftUI

/// « Mes prêts » (prêteur) et « Mes emprunts » (emprunteur), retards en premier (tri de l'API).
struct MyLoansView: View {
    let client: APIClient
    private let reminders = ReturnReminderScheduler()

    struct Content {
        let loans: [Loan]
        /// Titre des objets, par identifiant (`GET /loans` ne renvoie que `itemId`).
        let itemTitles: [String: String]
    }

    @State private var role: LoanRole = .borrower
    @State private var state: LoadState<Content> = .loading

    var body: some View {
        content
            .navigationTitle("Prêts")
            .safeAreaInset(edge: .top) {
                Picker("Rôle", selection: $role) {
                    Text("Mes prêts").tag(LoanRole.lender)
                    Text("Mes emprunts").tag(LoanRole.borrower)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .task(id: role) { await load() }
            .refreshable { await load() }
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
        case .loaded(let content) where content.loans.isEmpty:
            ContentUnavailableView(emptyTitle, systemImage: "tray", description: Text(emptyDescription))
        case .loaded(let content):
            List(content.loans) { loan in
                NavigationLink {
                    LoanDetailView(client: client, loanId: loan.id)
                } label: {
                    LoanRow(loan: loan, title: content.itemTitles[loan.itemId] ?? "Objet")
                }
            }
        }
    }

    private var emptyTitle: String {
        role == .lender ? "Aucun prêt" : "Aucun emprunt"
    }

    private var emptyDescription: String {
        role == .lender
            ? "Les demandes pour vos objets apparaîtront ici."
            : "Demandez un objet depuis sa fiche dans l'onglet Objets."
    }

    private func load() async {
        let role = self.role
        do {
            async let loans = client.loans(role: role)
            async let items = client.listItems()
            let (loadedLoans, loadedItems) = try await (loans, items)
            let titles = Dictionary(loadedItems.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
            state = .loaded(Content(loans: loadedLoans, itemTitles: titles))
            if role == .borrower {
                await reminders.sync(borrowedLoans: loadedLoans, itemTitles: titles, userId: client.userId)
            }
        } catch {
            state = .failed(userMessage(for: error))
        }
    }
}

private struct LoanRow: View {
    let loan: Loan
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                LoanStatusBadge(loan: loan)
            }
            Text("Du \(loan.startDate.displayText) au \(loan.endDate.displayText)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if loan.extension?.status == .requested {
                Text("Prolongation demandée")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }
}
