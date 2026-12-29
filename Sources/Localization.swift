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

// Localize only app-owned diagnostic strings at the presentation boundary.
// Git stderr and repository content are intentionally left unchanged.
extension L10n {
    static func diagnostic(_ source: String) -> String {
        guard language() == .english else { return source }
        if let translated = knownDiagnostics[source] { return translated }
        // Preserve dynamic identifiers and native diagnostic output.
        let templates: [(String, String, String, String)] = [
            ("Clé ", " indisponible. Ajoutez-la dans Réglages → IA.", "Key ", " is unavailable. Add it in Settings → AI."),
            ("Le fournisseur a refusé la requête (HTTP ", "). Vérifiez le modèle, la connexion et les crédits éventuels.", "The provider rejected the request (HTTP ", "). Check the model, connection and available credits."),
            ("La plage contient plus de ", " commits. Sélectionnez une base plus proche.", "The range contains more than ", " commits. Choose a closer base."),
            ("Git: commande échouée (", ").", "Git: command failed (", ")."),
            ("« ", " » désigne plusieurs références. Choisissez la branche ou le tag dans la liste.", "“", "” identifies multiple references. Choose the branch or tag in the list."),
            ("« ", " » est ambigu. Sélectionnez sa référence complète ou indiquez le SHA complet.", "“", "” is ambiguous. Select its full reference or enter the full SHA."),
            ("Référence « ", " » introuvable. Choisissez une branche ou un tag, ou saisissez le SHA d’un commit.", "Reference “", "” not found. Choose a branch or tag, or enter a commit SHA."),
            ("« ", " » ne désigne pas un commit unique et valide dans ce dépôt.", "“", "” does not identify a unique valid commit in this repository."),
            ("Déjà utilisé par « ", " ».", "Already used by “", "”."),
            ("Impossible de créer la branche de secours. Rebase annulé.\n", "", "Could not create the recovery branch. Rebase aborted.\n", "")
        ]
        for (prefix, suffix, englishPrefix, englishSuffix) in templates where source.hasPrefix(prefix) && source.hasSuffix(suffix) && source.count >= prefix.count + suffix.count {
            return englishPrefix + String(source.dropFirst(prefix.count).dropLast(suffix.count)) + englishSuffix
        }
        return source
    }
    private static let knownDiagnostics: [String: String] = [
        "Adresse SSH invalide.": "Invalid SSH address.",
        "Aperçu trop long pour le modèle local. Réduisez le diff.": "Preview too long for the local model. Shorten the diff.",
        "Aucun remote évident. Configurez un upstream ou utilisez le terminal.": "No unambiguous remote. Configure an upstream or use Terminal.",
        "Ce fournisseur ne nécessite pas de clé API.": "This provider does not require an API key.",
        "Choisissez un modèle Ollama installé localement, pas un modèle cloud.": "Choose an Ollama model installed locally, not a cloud model.",
        "Clé API invalide.": "Invalid API key.",
        "Clé Claude manquante.": "Claude API key is missing.",
        "Clé OpenAI manquante.": "OpenAI API key is missing.",
        "Diff incomplet ou non textuel.": "Incomplete or non-text diff.",
        "Dossier des modèles local non valide.": "Invalid local model folder.",
        "Empreinte SHA-256 incorrecte. Le fichier ne sera pas utilisé.": "Incorrect SHA-256 checksum. The file will not be used.",
        "Fichier binaire ou encodage non pris en charge.": "Binary file or unsupported encoding.",
        "Fichier binaire, encodage non UTF-8 ou trop volumineux.": "Binary, non-UTF-8 or oversized file.",
        "Git est introuvable. Ouvrez Réglages → Git pour le détecter ou l’installer.": "Git could not be found. Open Settings → Git to detect or install it.",
        "Génération locale trop longue. Réduisez le diff ou utilisez un autre fournisseur.": "Local generation took too long. Shorten the diff or use another provider.",
        "Historique illisible.": "Unreadable history.",
        "Homebrew introuvable. Installez le moteur manuellement.": "Homebrew not found. Install the engine manually.",
        "Hunk non pris en charge.": "Unsupported hunk.",
        "IA désactivée.": "AI is disabled.",
        "Identifiant Git invalide.": "Invalid Git ID.",
        "Impossible de modifier la clé dans le Trousseau.": "Could not update the key in Keychain.",
        "Impossible de préparer la génération locale.": "Could not prepare local generation.",
        "Impossible de retirer la clé du Trousseau.": "Could not remove the key from Keychain.",
        "Impossible d’enregistrer la clé dans le Trousseau.": "Could not save the key in Keychain.",
        "Impossible d’enregistrer le modèle vérifié.": "Could not save the verified model.",
        "Indexez des fichiers et terminez les opérations Git en cours.": "Stage files and finish any ongoing Git operations.",
        "La génération Claude n’a pas abouti.": "Claude generation did not complete.",
        "La génération OpenAI n’a pas abouti.": "OpenAI generation did not complete.",
        "Le graphe n'a pas pu être interprété.": "The graph could not be parsed.",
        "Le message proposé est inutilisable.": "The suggested message is unusable.",
        "Le modèle géré n’utilise pas d’API réseau.": "The managed local model does not use a network API.",
        "Le modèle local n’a pas produit un message valide. Réessayez avec un diff plus court.": "The local model did not produce a valid message. Try a shorter diff.",
        "Le modèle n’a pas été installé.": "The model was not installed.",
        "Le moteur local n’a pas abouti. Vérifiez la version de llama.cpp et la mémoire disponible.": "The local engine failed. Check the llama.cpp version and available memory.",
        "Libérez environ 2,4 Go pour installer le modèle.": "Free approximately 2.4 GB to install the model.",
        "L’IA n’a pas proposé de message de commit utilisable.": "AI did not produce a usable commit message.",
        "L’index a changé pendant la préparation. Réessayez.": "The index changed while preparing the request. Try again.",
        "L’installation Homebrew a échoué. Utilisez la commande ci-dessous dans Terminal pour voir le détail.": "Homebrew installation failed. Run the command below in Terminal for details.",
        "Marqueur final manquant.": "Missing closing marker.",
        "Moteur local absent. Installez llama.cpp (brew install llama.cpp) depuis Réglages → IA.": "Local engine missing. Install llama.cpp (brew install llama.cpp) from Settings → AI.",
        "Réponse IA invalide.": "Invalid AI response.",
        "Réponse locale invalide.": "Invalid local response.",
        "Sélectionnez un fournisseur et un modèle valides ; l’aperçu doit être non vide et limité à 20 000 caractères.": "Select a valid provider and model; the preview must contain 1–20,000 characters.",
        "Sélectionnez une branche locale avant de pousser.": "Select a local branch before pushing.",
        "Taille du modèle incorrecte. Téléchargez-le à nouveau.": "Incorrect model size. Download it again.",
        "Téléchargement du modèle refusé.": "Model download rejected.",
        "Téléchargement interrompu. Vérifiez votre connexion, puis réessayez.": "Download interrupted. Check your connection and try again.",
        "Téléchargement trop volumineux.": "Download is too large.",
        "Valeur vide ou invalide.": "Empty or invalid value.",
        "Version trop volumineuse.": "Version is too large.",
    ]
}
