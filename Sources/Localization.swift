import Foundation

/// Interface and commit-message languages are intentionally independent.
enum InterfaceLanguage: String, CaseIterable, Identifiable, Sendable {
    case french = "fr", english = "en"
    var id: String { rawValue }
    var name: String { self == .french ? "Français" : "English" }
    var locale: Locale { Locale(identifier: self == .french ? "fr_FR" : "en_US") }
}

enum L10n {
    static let storageKey = "asternodUILanguage"
    static func language(in defaults: UserDefaults = .standard) -> InterfaceLanguage {
        defaults.string(forKey: storageKey).flatMap(InterfaceLanguage.init(rawValue:)) ?? .french
    }
    static var locale: Locale { language().locale }
    /// Only known app copy is passed here. Never pass Git output or user content.
    /// Autoclosures prevent interpolating the unselected language.
    static func text(_ french: @autoclosure () -> String, _ english: @autoclosure () -> String,
                     language: InterfaceLanguage = language()) -> String {
        language == .english ? english() : french()
    }
    /// Invariant serialized labels are translated at their presentation boundary.
    static func label(_ source: String, language: InterfaceLanguage = language()) -> String {
        guard language == .english else { return source }
        return invariantLabels[source] ?? source
    }
    private static let invariantLabels: [String:String] = [
        "Tous":"All", "Favoris":"Favorites", "Modifiés":"Modified", "À sync.":"To sync",
        "Modifications":"Changes", "Historique":"History",
        "Conflits":"Conflicts", "Versions intégrales":"Entire file versions",
        "Bloc actif":"Active block", "Fichier fusionné":"Merged file", "Modifier":"Edit",
        "HEAD détachée":"Detached HEAD",
    ]
}
