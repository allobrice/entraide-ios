import EntraideCore
import SwiftUI

@main
struct EntraideApp: App {
    /// Configuration de développement : API locale, utilisateur factice.
    private let client = APIClient(baseURL: URL(string: "http://localhost:3000")!, userId: "u-alice")

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                CatalogView(client: client)
            }
        }
    }
}
