import SwiftUI
import AppKit

struct AsternodEditor:Identifiable {
    let id:String
    let name:String
    static let options=[
        AsternodEditor(id:"system",name:"Application par défaut de macOS"),
        AsternodEditor(id:"com.microsoft.VSCode",name:"Visual Studio Code"),
        AsternodEditor(id:"com.todesktop.230313mzl4w4u92",name:"Cursor"),
        AsternodEditor(id:"com.apple.dt.Xcode",name:"Xcode"),
        AsternodEditor(id:"com.apple.TextEdit",name:"TextEdit")
    ]
    static var available:[AsternodEditor]{options.filter{$0.id=="system" || NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0.id) != nil}}
    static func open(_ file:URL,preferred:String){
        if preferred != "system",let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:preferred){
            NSWorkspace.shared.open([file],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
        }else{NSWorkspace.shared.open(file)}
    }
}
struct AsternodSettings:View {
    @ObservedObject var store:Workspace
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
                general.tabItem{Label("Général",systemImage:"gearshape")}.tag("general")
                appearance.tabItem{Label("Apparence",systemImage:"paintbrush")}.tag("appearance")
                history.tabItem{Label("Historique",systemImage:"point.topleft.down.to.point.bottomright.curvepath")}.tag("history")
                review.tabItem{Label("Diff et fichiers",systemImage:"doc.text.magnifyingglass")}.tag("review")
                GitSetupView(store:store).tabItem{Label("Git",systemImage:"terminal")}.tag("git")
                CommitAISettings().tabItem{Label("IA",systemImage:"sparkles")}.tag("ai")
                ShortcutSettingsView().tabItem{Label("Raccourcis",systemImage:"keyboard")}.tag("shortcuts")
            }.padding(.horizontal,10).padding(.top,5)
            Divider()
            HStack(spacing:8){
                Image(systemName:"checkmark.circle.fill").foregroundStyle(green)
                Text("Enregistrés automatiquement").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Rétablir les réglages par défaut…"){resetConfirm=true}.font(.caption)
            }.padding(13).background(.bar)
        }.frame(width:700,height:540).preferredColorScheme(theme=="light" ? .light:theme=="dark" ? .dark:nil).tint(Color(red:0.36,green:0.32,blue:0.79))
            .alert("Rétablir les réglages ?",isPresented:$resetConfirm){Button("Annuler",role:.cancel){};Button("Rétablir"){AsternodPreferences.reset()}}message:{Text("Seules les préférences d’Asternod seront réinitialisées. Vos dépôts, branches, fichiers et configurations Git resteront intacts.")}
    }
    var general:some View{
        Form{
            Section("Actualisation"){
                Picker("Dépôt actif",selection:$localRefresh){Text("Manuelle").tag(0);Text("Toutes les 10 s").tag(10);Text("Toutes les 15 s").tag(15);Text("Toutes les 30 s").tag(30);Text("Toutes les minutes").tag(60);Text("Toutes les 2 min").tag(120)}
                Picker("Tous les dépôts",selection:$summaryRefresh){Text("Manuelle").tag(0);Text("Toutes les 30 s").tag(30);Text("Toutes les minutes").tag(60);Text("Toutes les 2 min").tag(120);Text("Toutes les 5 min").tag(300)}
                Text("L’actualisation lit l’état local. Elle ne lance jamais un Fetch, un Pull ou un Push.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Navigation"){
                Picker("Éditeur externe",selection:$editor){
                    ForEach(AsternodEditor.available){option in Text(option.name).tag(option.id)}
                    if !AsternodEditor.available.contains(where:{$0.id==editor}){Text("Éditeur indisponible (macOS par défaut)").tag(editor)}
                }
                Toggle("Ouvrir le premier fichier lors d’une comparaison",isOn:$autoOpenReview)
                Toggle("Regrouper les caches générés automatiquement",isOn:$generatedGroup)
                Text("Les caches restent visibles, même lorsque ce regroupement est désactivé.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Configuration"){
                Button{openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showOnboarding=true}label:{Label("Relancer l’assistant de configuration…",systemImage:"wand.and.stars")}
                    .disabled(store.busy || store.resolutionOpen)
                Text("Revoir Git, l’import des dépôts, les options IA et les raccourcis sans réinitialiser vos préférences.").font(.caption).foregroundStyle(.secondary)
            }
            Section("À propos"){
                LabeledContent("Version",value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—")
                Text("Client Git local, sans serveur ni abonnement. Les confirmations et protections Git restent actives.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    var appearance:some View{
        Form{
            Section("Interface"){
                Toggle("Afficher le raccourci dans la barre des menus",isOn:$menuBarExtra)
                Picker("Thème",selection:$theme){Text("Système").tag("system");Text("Clair").tag("light");Text("Sombre").tag("dark")}.pickerStyle(.segmented)
                Picker("Densité des listes",selection:$density){Text("Compacte").tag("compact");Text("Standard").tag("normal");Text("Confortable").tag("comfortable")}.pickerStyle(.segmented)
                Text("La densité s’applique aux branches, aux commits et aux listes de fichiers.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Disposition"){
                VStack(alignment:.leading,spacing:4){
                    HStack{Text("Largeur du graphe");Spacer();Text("\(Int(graphRatio*100)) %").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$graphRatio,in:0.40...0.78,step:0.01)
                }
                VStack(alignment:.leading,spacing:4){
                    HStack{Text("Hauteur du graphe (diff ouvert)");Spacer();Text("\(Int(diffRatio*100)) %").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$diffRatio,in:0.25...0.75,step:0.01)
                }
                Button("Réinitialiser la disposition"){graphRatio=0.65;diffRatio=0.52}
                Text("Vous pouvez également glisser les séparateurs dans la fenêtre principale.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Branches"){
                Toggle("Déplier les branches locales",isOn:$localOpen)
                Toggle("Déplier les branches distantes",isOn:$remoteOpen)
            }
        }.formStyle(.grouped)
    }
    var history:some View{
        Form {
            Section("Chargement"){
                Picker("Périmètre",selection:$allBranches){Text("Toutes les branches").tag(true);Text("Branche active").tag(false)}
                Picker("Commits par lot",selection:$pageSize){ForEach([100,250,500,1000],id:\.self){n in Text("\(n)").tag(n)}}
                Text("Chargez les commits par lots, jusqu’à 5 000. La recherche porte sur les commits chargés.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Graphe"){
                Picker("Espacement des voies",selection:$laneScale){Text("Compact").tag(0.75);Text("Normal").tag(1.0);Text("Large").tag(1.35)}.pickerStyle(.segmented)
                Toggle("Afficher les références de branches et tags",isOn:$showRefs)
            }
            Section("Colonnes"){
                Toggle("Auteur (si la fenêtre est assez large)",isOn:$showAuthor)
                Toggle("Date",isOn:$showDate)
                Toggle("SHA court (si la fenêtre est assez large)",isOn:$showSHA)
            }
        }.formStyle(.grouped)
    }
    var review:some View{
        Form{
            Section("Présentation"){
                Picker("Comparaison",selection:$sideBySide){Text("Unifiée").tag(false);Text("Côte à côte").tag(true)}.pickerStyle(.segmented)
                Picker("Diff modifiable",selection:$compareMode){Text("Sélection des lignes").tag(false);Text("Comparaison").tag(true)}.pickerStyle(.segmented)
                Toggle("Afficher les numéros de ligne",isOn:$lineNumbers)
                VStack(alignment:.leading,spacing:4){
                    HStack{Text("Taille du code");Spacer();Text("\(Int(fontSize)) pt").monospacedDigit().foregroundStyle(.secondary)}
                    Slider(value:$fontSize,in:10...18,step:1)
                }
            }
            Section("Aperçu"){
                VStack(alignment:.leading,spacing:0){
                    HStack(spacing:10){if lineNumbers{Text("12").foregroundStyle(.secondary).frame(width:24,alignment:.trailing)};Text("−").foregroundStyle(.red);Text("let title = \"Avant\"").foregroundStyle(.red);Spacer()}.padding(6).background(Color.red.opacity(0.08))
                    HStack(spacing:10){if lineNumbers{Text("12").foregroundStyle(.secondary).frame(width:24,alignment:.trailing)};Text("+").foregroundStyle(green);Text("let title = \"Après\"").foregroundStyle(green);Spacer()}.padding(6).background(green.opacity(0.10))
                }.font(.system(size:CGFloat(AsternodPreferences.fontSize(fontSize)),design:.monospaced)).clipShape(RoundedRectangle(cornerRadius:5))
            }
        }.formStyle(.grouped)
    }
}

