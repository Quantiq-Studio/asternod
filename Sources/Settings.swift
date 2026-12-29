import SwiftUI
import AppKit

struct AsternodEditor:Identifiable {
    let id:String
    let name:String
    static var options:[AsternodEditor] { [
        AsternodEditor(id:"system",name:L10n.text("Application par défaut de macOS", "macOS default application")),
        AsternodEditor(id:"com.microsoft.VSCode",name:"Visual Studio Code"),
        AsternodEditor(id:"com.todesktop.230313mzl4w4u92",name:"Cursor"),
        AsternodEditor(id:"com.apple.dt.Xcode",name:"Xcode"),
        AsternodEditor(id:"com.apple.TextEdit",name:"TextEdit")
    ] }
    static var available:[AsternodEditor]{options.filter{$0.id=="system" || NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0.id) != nil}}
    static func open(_ file:URL,preferred:String){
        if preferred != "system",let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:preferred){
            NSWorkspace.shared.open([file],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
        }else{NSWorkspace.shared.open(file)}
    }
}
struct AsternodSettings:View {
    @ObservedObject var store:Workspace
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    @AppStorage("gitlaneTheme") private var theme="system"
    @AppStorage("arborMenuBarExtra") private var menuBarExtra=true
    @AppStorage("arborDensity") private var density="normal"
    @AppStorage("unifiedGraphRatio") private var graphRatio=0.65
    @AppStorage("unifiedDiffRatio") private var diffRatio=0.52
    @AppStorage("graphLaneScale") private var laneScale=1.0
    @AppStorage("graphAllBranches") private var allBranches=true
    @AppStorage("graphPageSize") private var pageSize=250
    @AppStorage("graphShowAuthor") private var showAuthor=true
    @AppStorage("graphShowDate") private var showDate=true
    @AppStorage("graphShowSHA") private var showSHA=true
    @AppStorage("graphShowRefs") private var showRefs=true
    @AppStorage("arborLocalBranchesOpen") private var localOpen=true
    @AppStorage("arborRemoteBranchesOpen") private var remoteOpen=false
    @AppStorage("arborGeneratedGroup") private var generatedGroup=true
    @AppStorage("autoOpenReviewFile") private var autoOpenReview=false
    @AppStorage("diffFontSize") private var fontSize=11.0
    @AppStorage("diffSideBySide") private var sideBySide=false
    @AppStorage("partialCompareMode") private var compareMode=false
    @AppStorage("diffLineNumbers") private var lineNumbers=true
    @AppStorage("arborLocalRefresh") private var localRefresh=15
    @AppStorage("arborSummaryRefresh") private var summaryRefresh=60
    @AppStorage("arborEditor") private var editor="system"
    @Environment(\.openWindow) private var openWindow
    @State private var resetConfirm=false
    @AppStorage("asternodSettingsTab") private var settingsTab="general"
    private let green=Color(red:0.19,green:0.47,blue:0.38)
    var body:some View {
        VStack(spacing:0){
            TabView(selection:$settingsTab){
                general.tabItem{Label(L10n.text("Général", "General"),systemImage:"gearshape")}.tag("general")
                appearance.tabItem{Label(L10n.text("Apparence", "Appearance"),systemImage:"paintbrush")}.tag("appearance")
                history.tabItem{Label(L10n.text("Historique", "History"),systemImage:"point.topleft.down.to.point.bottomright.curvepath")}.tag("history")
                review.tabItem{Label(L10n.text("Diff et fichiers", "Diff & files"),systemImage:"doc.text.magnifyingglass")}.tag("review")
                GitSetupView(store:store).tabItem{Label("Git",systemImage:"terminal")}.tag("git")
                CommitAISettings().tabItem{Label(L10n.text("IA", "AI"),systemImage:"sparkles")}.tag("ai")
                ShortcutSettingsView().tabItem{Label(L10n.text("Raccourcis", "Shortcuts"),systemImage:"keyboard")}.tag("shortcuts")
            }.padding(.horizontal,10).padding(.top,5)
            Divider()
            HStack(spacing:8){
                Image(systemName:"checkmark.circle.fill").foregroundStyle(green)
                Text(L10n.text("Enregistrés automatiquement", "Saved automatically")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Rétablir les réglages par défaut…", "Restore default settings…")){resetConfirm=true}.font(.caption)
            }.padding(13).background(.bar)
        }.frame(width:700,height:540).preferredColorScheme(theme=="light" ? .light:theme=="dark" ? .dark:nil).tint(Color(red:0.36,green:0.32,blue:0.79))
            .alert(L10n.text("Rétablir les réglages ?", "Restore settings?"),isPresented:$resetConfirm){Button(L10n.text("Annuler", "Cancel"),role:.cancel){};Button(L10n.text("Rétablir", "Restore")){AsternodPreferences.reset()}}message:{Text(L10n.text("Seules les préférences d’Asternod seront réinitialisées. Vos dépôts, branches, fichiers et configurations Git resteront intacts.", "Only Asternod preferences will be reset. Your repositories, branches, files and Git configurations remain unchanged."))}
    }
    var general:some View{
        Form{
            Section(L10n.text("Langue de l’interface", "Interface language")){
                Picker(L10n.text("Langue", "Language"), selection:$interfaceLanguage){
                    ForEach(InterfaceLanguage.allCases){ language in Text(language.name).tag(language) }
                }
                Text(L10n.text("Ce réglage est indépendant de la langue des messages de commit.", "This setting is independent of the commit message language.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("Actualisation", "Refresh")){
                Picker(L10n.text("Dépôt actif", "Active repository"),selection:$localRefresh){Text(L10n.text("Manuelle", "Manual")).tag(0);Text(L10n.text("Toutes les 10 s", "Every 10 s")).tag(10);Text(L10n.text("Toutes les 15 s", "Every 15 s")).tag(15);Text(L10n.text("Toutes les 30 s", "Every 30 s")).tag(30);Text(L10n.text("Toutes les minutes", "Every minute")).tag(60);Text(L10n.text("Toutes les 2 min", "Every 2 min")).tag(120)}
                Picker(L10n.text("Tous les dépôts", "All repositories"),selection:$summaryRefresh){Text(L10n.text("Manuelle", "Manual")).tag(0);Text(L10n.text("Toutes les 30 s", "Every 30 s")).tag(30);Text(L10n.text("Toutes les minutes", "Every minute")).tag(60);Text(L10n.text("Toutes les 2 min", "Every 2 min")).tag(120);Text(L10n.text("Toutes les 5 min", "Every 5 min")).tag(300)}
                Text(L10n.text("L’actualisation lit l’état local. Elle ne lance jamais un Fetch, un Pull ou un Push.", "Refresh reads local state. It never runs Fetch, Pull or Push.")).font(.caption).foregroundStyle(.secondary)
            }
            Section("Navigation"){
                Picker(L10n.text("Éditeur externe", "External editor"),selection:$editor){
                    ForEach(AsternodEditor.available){option in Text(option.name).tag(option.id)}
                    if !AsternodEditor.available.contains(where:{$0.id==editor}){Text(L10n.text("Éditeur indisponible (macOS par défaut)", "Editor unavailable (macOS default)")).tag(editor)}
                }
                Toggle(L10n.text("Ouvrir le premier fichier lors d’une comparaison", "Open the first file during comparison"),isOn:$autoOpenReview)
                Toggle(L10n.text("Regrouper les caches générés automatiquement", "Group automatically generated caches"),isOn:$generatedGroup)
                Text(L10n.text("Les caches restent visibles, même lorsque ce regroupement est désactivé.", "Caches remain visible even when grouping is disabled.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("Configuration", "Setup")){
                Button{openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showOnboarding=true}label:{Label(L10n.text("Relancer l’assistant de configuration…", "Reopen setup assistant…"),systemImage:"wand.and.stars")}
                    .disabled(store.busy || store.resolutionOpen)
                Text(L10n.text("Revoir Git, l’import des dépôts, les options IA et les raccourcis sans réinitialiser vos préférences.", "Review Git, repository imports, AI options and shortcuts without resetting your preferences.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("À propos", "About")){
                LabeledContent("Version",value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—")
                Text(L10n.text("Client Git local, sans serveur ni abonnement. Les confirmations et protections Git restent actives.", "Local Git client, without servers or subscriptions. Git confirmations and safeguards remain enabled.")).font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    var appearance:some View{
        Form{
            Section("Interface"){
                Toggle(L10n.text("Afficher le raccourci dans la barre des menus", "Show shortcut in the menu bar"),isOn:$menuBarExtra)
                Picker(L10n.text("Thème", "Theme"),selection:$theme){Text(L10n.text("Système", "System")).tag("system");Text(L10n.text("Clair", "Light")).tag("light");Text(L10n.text("Sombre", "Dark")).tag("dark")}.pickerStyle(.segmented)
                Picker(L10n.text("Densité des listes", "List density"),selection:$density){Text(L10n.text("Compacte", "Compact")).tag("compact");Text("Standard").tag("normal");Text(L10n.text("Confortable", "Comfortable")).tag("comfortable")}.pickerStyle(.segmented)
                Text(L10n.text("La densité s’applique aux branches, aux commits et aux listes de fichiers.", "Density applies to branches, commits and file lists.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("Disposition", "Layout")){
                VStack(alignment:.leading,spacing:4){
                    HStack{Text(L10n.text("Largeur du graphe", "Graph width"));Spacer();Text("\(Int(graphRatio*100)) %").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$graphRatio,in:0.40...0.78,step:0.01)
                }
                VStack(alignment:.leading,spacing:4){
                    HStack{Text(L10n.text("Hauteur du graphe (diff ouvert)", "Graph height (diff open)"));Spacer();Text("\(Int(diffRatio*100)) %").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$diffRatio,in:0.25...0.75,step:0.01)
                }
                Button(L10n.text("Réinitialiser la disposition", "Reset layout")){graphRatio=0.65;diffRatio=0.52}
                Text(L10n.text("Vous pouvez également glisser les séparateurs dans la fenêtre principale.", "You can also drag dividers in the main window.")).font(.caption).foregroundStyle(.secondary)
            }
            Section("Branches"){
                Toggle(L10n.text("Déplier les branches locales", "Expand local branches"),isOn:$localOpen)
                Toggle(L10n.text("Déplier les branches distantes", "Expand remote branches"),isOn:$remoteOpen)
            }
        }.formStyle(.grouped)
    }
    var history:some View{
        Form {
            Section(L10n.text("Chargement", "Loading")){
                Picker(L10n.text("Périmètre", "Scope"),selection:$allBranches){Text(L10n.text("Toutes les branches", "All branches")).tag(true);Text(L10n.text("Branche active", "Active branch")).tag(false)}
                Picker(L10n.text("Commits par lot", "Commits per batch"),selection:$pageSize){ForEach([100,250,500,1000],id:\.self){n in Text("\(n)").tag(n)}}
                Text(L10n.text("Chargez les commits par lots, jusqu’à 5 000. La recherche porte sur les commits chargés.", "Load commits in batches, up to 5,000. Search covers loaded commits.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("Graphe", "Graph")){
                Picker(L10n.text("Espacement des voies", "Lane spacing"),selection:$laneScale){Text("Compact").tag(0.75);Text("Normal").tag(1.0);Text(L10n.text("Large", "Wide")).tag(1.35)}.pickerStyle(.segmented)
                Toggle(L10n.text("Afficher les références de branches et tags", "Show branch and tag references"),isOn:$showRefs)
            }
            Section(L10n.text("Colonnes", "Columns")){
                Toggle(L10n.text("Auteur (si la fenêtre est assez large)", "Author (when window is wide enough)"),isOn:$showAuthor)
                Toggle("Date",isOn:$showDate)
                Toggle(L10n.text("SHA court (si la fenêtre est assez large)", "Short SHA (when window is wide enough)"),isOn:$showSHA)
            }
        }.formStyle(.grouped)
    }
    var review:some View{
        Form{
            Section(L10n.text("Présentation", "Display")){
                Picker(L10n.text("Comparaison", "Comparison"),selection:$sideBySide){Text(L10n.text("Unifiée", "Unified")).tag(false);Text(L10n.text("Côte à côte", "Side by side")).tag(true)}.pickerStyle(.segmented)
                Picker(L10n.text("Diff modifiable", "Editable diff"),selection:$compareMode){Text(L10n.text("Sélection des lignes", "Line selection")).tag(false);Text(L10n.text("Comparaison", "Comparison")).tag(true)}.pickerStyle(.segmented)
                Toggle(L10n.text("Afficher les numéros de ligne", "Show line numbers"),isOn:$lineNumbers)
                VStack(alignment:.leading,spacing:4){
                    HStack{Text(L10n.text("Taille du code", "Code size"));Spacer();Text("\(Int(fontSize)) pt").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$fontSize,in:10...18,step:1)
                }
            }
            Section(L10n.text("Aperçu", "Preview")){
                VStack(alignment:.leading,spacing:0){
                    HStack(spacing:10){if lineNumbers{Text("12").foregroundStyle(.secondary).frame(width:24,alignment:.trailing)};Text("−").foregroundStyle(.red);Text("let title = \"Avant\"").foregroundStyle(.red);Spacer()}.padding(6).background(Color.red.opacity(0.08))
                    HStack(spacing:10){if lineNumbers{Text("12").foregroundStyle(.secondary).frame(width:24,alignment:.trailing)};Text("+").foregroundStyle(green);Text("let title = \"Après\"").foregroundStyle(green);Spacer()}.padding(6).background(green.opacity(0.10))
                }.font(.system(size:CGFloat(AsternodPreferences.fontSize(fontSize)),design:.monospaced)).clipShape(RoundedRectangle(cornerRadius:5))
            }
        }.formStyle(.grouped)
    }
}

