import EntraideCore
import SwiftUI

struct ItemDetailView: View {
    let client: APIClient
    let itemId: String
    @State private var state: LoadState<ItemDetailResponse> = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .failed(let message):
                ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
            case .loaded(let detail):
                Form {
                    Section {
                        Text(detail.item.description)
                        LabeledContent("Catégorie", value: detail.item.category.label)
                    }
                    Section("Prêté par") {
                        Text("\(detail.owner.displayName) (\(detail.owner.neighborhood))")
                    }
                }
                .navigationTitle(detail.item.title)
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            state = .loaded(try await client.item(id: itemId))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
