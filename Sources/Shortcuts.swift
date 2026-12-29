import Foundation

enum ShortcutAction:String,CaseIterable,Identifiable,Sendable {
    case palette,changes,graphSearch,stash,worktrees,recovery,compare,interactiveRebase,addRepo,cloneRepo,refresh
    var id:String{rawValue}
    var title:String{
        switch self{
        case .palette:return "Actions rapides"
        case .changes:return "Modifications locales"
        case .graphSearch:return "Rechercher dans le graphe"
        case .stash:return "Stashes"
        case .worktrees:return "Worktrees"
        case .recovery:return "Récupération Git (reflog)"
        case .compare:return "Comparer deux références"
        case .interactiveRebase:return "Rebase interactif"
        case .addRepo:return "Ajouter un dépôt"
        case .cloneRepo:return "Cloner un dépôt"
        case .refresh:return "Actualiser l’état local"
        }
    }
    var explanation:String{
        switch self{
        case .palette:return "Trouver un dépôt, une branche ou une commande."
        case .changes:return "Afficher les changements et le formulaire de commit."
        case .graphSearch:return "Placer le curseur dans la recherche de commits."
        case .stash:return "Consulter les changements mis de côté."
        case .worktrees:return "Ouvrir les arbres de travail."
        case .recovery:return "Consulter les derniers mouvements de HEAD."
        case .compare:return "Ouvrir une comparaison en lecture seule."
        case .interactiveRebase:return "Ouvrir le plan, sans lancer de réécriture."
        case .addRepo:return "Choisir un dépôt Git local."
        case .cloneRepo:return "Ouvrir le formulaire de clonage."
        case .refresh:return "Relire Git local, sans contacter le distant."
        }
    }
    var defaultBinding:ShortcutBinding{
        switch self{
        case .palette:return .init(key:"k")
        case .changes:return .init(key:"1")
        case .graphSearch:return .init(key:"f")
        case .stash:return .init(key:"4")
        case .worktrees:return .init(key:"5")
        case .recovery:return .init(key:"6")
        case .compare:return .init(key:"b",modifier:.commandShift)
        case .interactiveRebase:return .init(key:"r",modifier:.commandOption)
        case .addRepo:return .init(key:"o")
        case .cloneRepo:return .init(key:"o",modifier:.commandShift)
        case .refresh:return .init(key:"r")
        }
    }
}
enum ShortcutModifier:String,CaseIterable,Codable,Identifiable,Sendable {
    case command,commandShift,commandOption,commandOptionShift
    var id:String{rawValue}
    var label:String{
        switch self{
        case .command:return "⌘"
        case .commandShift:return "⇧⌘"
        case .commandOption:return "⌥⌘"
        case .commandOptionShift:return "⌥⇧⌘"
        }
    }
}
struct ShortcutBinding:Codable,Equatable,Hashable,Sendable {
    var key:String
    var modifier:ShortcutModifier = .command
    var enabled=true
    var label:String{enabled ? modifier.label+key.uppercased():"—"}
}
struct ShortcutConfiguration:Sendable {
    static let storageKey="asternodShortcutsV1"
    static let allowedKeys=Array("abcdefghijklmnopqrstuvwxyz0123456789").map(String.init)
    private var overrides:[String:ShortcutBinding]=[:]
    init(raw:String=""){
        if let data=raw.data(using:.utf8),let decoded=try? JSONDecoder().decode([String:ShortcutBinding].self,from:data){
            // Validate the effective set rather than order-dependent edits: a disabled
            // shortcut may intentionally free a key used by another action.
            for action in ShortcutAction.allCases{
                if let b=decoded[action.rawValue]{overrides[action.rawValue]=normalized(b)}
            }
            if ShortcutAction.allCases.contains(where:{validationError(binding($0),for:$0) != nil}){overrides=[:]}
        }
    }
    var raw:String{
        (try? JSONEncoder().encode(overrides)).flatMap{String(data:$0,encoding:.utf8)} ?? ""
    }
    func binding(_ action:ShortcutAction)->ShortcutBinding{overrides[action.rawValue] ?? action.defaultBinding}
    private func normalized(_ b:ShortcutBinding)->ShortcutBinding{
        ShortcutBinding(key:b.key.lowercased(),modifier:b.modifier,enabled:b.enabled)
    }
    func validationError(_ proposed:ShortcutBinding,for action:ShortcutAction)->String?{
        let b=normalized(proposed)
        if !Self.allowedKeys.contains(b.key){return "Choisis une lettre ou un chiffre."}
        if !b.enabled{return nil}
        if b.modifier == .command && ["q","w","h","m","c","v","x","a","z","s","n","p","t"].contains(b.key){return "Ce raccourci est réservé à macOS ou aux champs de texte."}
        if b.modifier == .commandShift && ["q","w","z","s","n"].contains(b.key){return "Ce raccourci est réservé à macOS."}
        if b.modifier == .commandOption && ["h","w","q"].contains(b.key){return "Ce raccourci est réservé à macOS."}
        if let collision=ShortcutAction.allCases.first(where:{$0 != action && binding($0).enabled && normalized(binding($0))==b}){
            return "Déjà utilisé par « "+collision.title+" »."
        }
        return nil
    }
    mutating func set(_ proposed:ShortcutBinding,for action:ShortcutAction)throws{
        let normalized=normalized(proposed)
        if let reason=validationError(normalized,for:action){throw GitFailure(message:reason)}
        overrides[action.rawValue]=normalized
    }
    mutating func reset(){overrides=[:]}
}
