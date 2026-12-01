import UIKit

/// The two games DOYOURWORK used to have built in, now apps of their own. A game's button only shows
/// once that game is installed (`isInstalled`); opening it launches the game through its URL scheme.
/// If it has gone since, the App Store opens instead. Nothing is passed to the game: it stands
/// alone. As on Android (`GameApp`).
enum GameApp: CaseIterable {
    case clearTheGrid, eatThePrey

    /// Each game app registers this scheme (see its Info.plist in the doyourwork-games repo).
    var scheme: String {
        switch self {
        case .clearTheGrid: "cleargrid"
        case .eatThePrey: "eattheprey"
        }
    }

    var name: String {
        switch self {
        case .clearTheGrid: "Clear the Grid"
        case .eatThePrey: "Eat the Prey"
        }
    }

    /// The App Store id from App Store Connect, once the app record exists. Until then, a search.
    var appStoreID: String? { nil }

    var storeURL: URL {
        if let id = appStoreID { return URL(string: "https://apps.apple.com/app/id\(id)")! }
        let term = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        return URL(string: "https://apps.apple.com/search?term=\(term)")!
    }

    /// `canOpenURL` only answers for schemes listed in LSApplicationQueriesSchemes (project.yml).
    @MainActor var isInstalled: Bool { UIApplication.shared.canOpenURL(URL(string: "\(scheme)://")!) }

    @MainActor func open() {
        UIApplication.shared.open(URL(string: "\(scheme)://")!) { opened in
            if !opened { UIApplication.shared.open(storeURL) }
        }
    }
}
