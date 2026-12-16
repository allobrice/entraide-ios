import EntraideCore
import SwiftUI

struct CatalogView: View {
    let client: APIClient
    @State private var category: ItemCategory?
    @State private var state: LoadState<[Item]> = .loading

    var body: some View {
        content
            .navigationTitle("Objets à emprunter")
            .toolbar {
                Menu {
                    Picker("Catégorie", selection: $category) {
                        Text("Toutes").tag(ItemCategory?.none)
                        ForEach(ItemCategory.allCases, id: \.self) { category in
                            Text(category.label).tag(ItemCategory?.some(category))
                        }
                    }
                } label: {
                    Label("Catégorie", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
            .task(id: category) { await load() }
            .refreshable { await load() }
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
        case .loaded(let items):
            List(items) { item in
                NavigationLink(value: item.id) {
                    VStack(alignment: .leading) {
                        Text(item.title).font(.headline)
                        Text(item.category.label).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                ItemDetailView(client: client, itemId: id)
            }
        }
    }

    private func load() async {
        state = .loading
        do {
            state = .loaded(try await client.listItems(category: category))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
