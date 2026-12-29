import Foundation
@main struct LocalizationSmoke {
    static func check(_ result:Bool,_ message:String) {
        guard result else {fatalError(message)}
        print("PASS \(message)")
    }
    static func main() throws {
        if let arg=CommandLine.arguments.firstIndex(of:"-asternodUILanguage"),CommandLine.arguments.count>arg+1 {
            let lang=InterfaceLanguage(rawValue:CommandLine.arguments[arg+1])!
            check(L10n.language()==lang,"Actual default language from isolated process argument")
            check(ShortcutAction.refresh.title==(lang == .english ? "Refresh local state":"Actualiser l’état local"),"Actual shortcut title follows selected language")
            check(OnboardingStep.welcome.title==(lang == .english ? "Welcome":"Bienvenue"),"Actual onboarding title follows selected language")
            check(ChangeKind.modified.title==(lang == .english ? "Modified":"Modifié"),"Actual diff status follows selected language")
            check(GitFailure(message:"Sélectionnez une branche locale avant de pousser.").localizedDescription == (lang == .english ? "Select a local branch before pushing.":"Sélectionnez une branche locale avant de pousser."),"Internal Git diagnostic follows interface language")
            check(ManagedLocalError(message:"Réponse locale invalide.").localizedDescription == (lang == .english ? "Invalid local response.":"Réponse locale invalide."),"Local AI diagnostic follows interface language")
            check(GitFailure(message:"fatal: invalid object name 'feature/test'").localizedDescription == "fatal: invalid object name 'feature/test'","Raw Git error stays unmodified")
            check(GitFailure(message:"Git: commande échouée (17).").localizedDescription == (lang == .english ? "Git: command failed (17).":"Git: commande échouée (17)."),"Dynamic diagnostic preserves exit status")
            let staged=CommitAIInput(head:"fictitious",index:"fixture",summary:"M Sources/Test.swift",patch:"+new")
            let preview=staged.preview(includePatch:true,language:"Français",conventional:true)
            check(preview.contains(lang == .english ? "Default language: French":"Langue par défaut : Français"),"Preview copy follows UI language; commit language remains French")
            check(LocalCompletionConfiguration.outputLanguage(input:preview,directive:"") == .french && LocalCompletionConfiguration.requiresConventional(input:preview,directive:""),"Both preview languages preserve local model controls")
            return
        }
        let suite="asternod-localization-fixture-\(UUID().uuidString)"
        let defaults=UserDefaults(suiteName:suite)!
        defer{defaults.removePersistentDomain(forName:suite)}
        check(L10n.language(in:defaults) == .french,"French is fresh-install default")
        defaults.set("Français",forKey:"commitAILanguage")
        defaults.set(InterfaceLanguage.english.rawValue,forKey:L10n.storageKey)
        check(L10n.language(in:UserDefaults(suiteName:suite)!) == .english,"English persists in reopened preferences")
        check(defaults.string(forKey:"commitAILanguage")=="Français","Commit language remains independent")
        check(L10n.text("Réglages","Settings",language:.english)=="Settings","English copy")
        check(L10n.text("Réglages","Settings",language:.french)=="Réglages","French copy")
        check(L10n.label("Favoris",language:.english)=="Favorites","Stable enum label presented in English")
        check(L10n.label("Favoris",language:.french)=="Favoris","Stable enum label presented in French")
        check(L10n.label("my/branch",language:.english)=="my/branch","Unknown invariant label unchanged")
        defaults.set(InterfaceLanguage.french.rawValue,forKey:L10n.storageKey)
        check(L10n.language(in:UserDefaults(suiteName:suite)!) == .french,"Switch back to French persists")
        defaults.set("unknown",forKey:L10n.storageKey)
        check(L10n.language(in:defaults) == .french,"Unknown language safely falls back to French")
        check(WorkspaceActions.didFinishCommit(args:["commit","-m","fixture"],status:0),"Successful commit signals draft clearing in either language")
        check(!WorkspaceActions.didFinishCommit(args:["commit","-m","fixture"],status:1),"Failed commit preserves draft")
        check(!WorkspaceActions.didFinishCommit(args:["push"],status:0),"Other successful operation preserves draft")
        check(InterfaceLanguage.english.locale.identifier=="en_US" && InterfaceLanguage.french.locale.identifier=="fr_FR","Native locale follows preference")
        check(AsternodPreferences.defaultValues["asternodUILanguage"] as? String=="fr","Default reset returns UI to French")
    }
}
