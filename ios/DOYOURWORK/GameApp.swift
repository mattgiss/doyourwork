import UIKit

/// The two games DOYOURWORK used to have built in, now apps of their own. Opening one launches it
/// through its URL scheme if it's installed, and otherwise shows it in the App Store. Nothing is
/// passed to the game: it stands alone. As on Android (`GameApp`).
enum GameApp {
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

    /// `open` reports false when no installed app handles the scheme, so no
    /// LSApplicationQueriesSchemes entry is needed.
    @MainActor func open() {
        UIApplication.shared.open(URL(string: "\(scheme)://")!) { opened in
            if !opened { UIApplication.shared.open(storeURL) }
        }
    }
}
