# entraide-ios

App iOS de l'app de voisinage Entraide : Swift 6, SwiftUI, iOS 17. Consomme `entraide-api` (contrat : `openapi.yaml` du repo `allobrice/entraide-api`).

- `Sources/EntraideCore/` : Swift Package sans UI — modèles du contrat (`Models.swift`), client HTTP `async/await` (`APIClient.swift`, transport injectable).
- `Tests/EntraideCoreTests/` : XCTest du package, avec `StubTransport` (aucun réseau).
- `App/Entraide/` : écrans SwiftUI (un fichier par écran), qui n'appellent l'API que par `APIClient`.

## Compilation

**Cet environnement de développement n'a ni Swift ni Xcode** : le code n'y est ni compilé ni testé. En conséquence :

- écrire du Swift idiomatique et cohérent avec l'existant, relu ligne à ligne (types, `async`, optionnels, `Sendable`) ;
- ajouter les tests XCTest correspondants, même s'ils ne peuvent pas être lancés ici ;
- un critère « compile » ou « tests verts » ne peut pas être vérifié ici : le dire explicitement dans le compte rendu plutôt que de l'affirmer.

Sur un Mac : `swift test` (package) ; l'app s'ouvre dans Xcode en ajoutant `App/Entraide` à une cible iOS qui dépend du package local.

## Conventions

- Modèles `Codable`, `Equatable`, `Sendable`, alignés sur le contrat ; dates ISO 8601 UTC décodées par `APIClient.decoder`.
- Un écran = une vue + son `LoadState`. Textes de l'interface en français.
- Travail par branche et pull request ; jamais de push direct sur `main`.
