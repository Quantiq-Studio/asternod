import SwiftUI
import AppKit

private enum OnboardingPanel:String,Identifiable {
    case git,clone,assistant,localModel,shortcuts
    var id:String{rawValue}
    var title:String{
        switch self{
        case .git:return "Configuration Git"
        case .clone:return "Cloner un dépôt"
        case .assistant:return "Assistant de commit"
        case .localModel:return "Installer l’IA locale"
        case .shortcuts:return "Raccourcis"
        }
    }
}

private enum OnboardingGitStatus:Sendable {
    case checking,available(version:String,identityConfigured:Bool),unavailable
    var ready:Bool{if case .available=self{return true};return false}
    var identityConfigured:Bool{if case .available(_,let configured)=self{return configured};return false}
    var version:String?{if case .available(let version,_)=self{return version};return nil}
    var isChecking:Bool{if case .checking=self{return true};return false}
    static func probe()->Self{
        guard let executable=GitInstallation.resolve() else{return .unavailable}
        let home=GitInstallation.home
        let version=Git.run(home,["--version"],read:true,executable:executable)
        guard version.ok,!version.trimmed.isEmpty else{return .unavailable}
        // No configuration is changed. Only two relevant non-secret settings
        // are checked; the wizard deliberately does not display their values.
        let name=Git.run(home,["config","--get","user.name"],read:true,executable:executable)
        let email=Git.run(home,["config","--get","user.email"],read:true,executable:executable)
        return .available(version:version.trimmed,identityConfigured:name.ok && !name.trimmed.isEmpty && email.ok && !email.trimmed.isEmpty)
    }
}

/// All actual setup operations are the existing Git/clone/AI/settings flows.
/// Opening or advancing the wizard only reads Git's state; installs, cloning,
/// choosing a provider, and config writes require a deliberate control action.
struct AsternodOnboardingView:View {
    @ObservedObject var store:Workspace
    let onFinish:()->Void
    @State private var progress=OnboardingProgress()
    @State private var panel:OnboardingPanel?
    @State private var gitStatus:OnboardingGitStatus = .checking
    @State private var gitToken=UUID()
    @AppStorage("commitAIProvider") private var provider:CommitAIProvider = .off
    @AppStorage(ShortcutConfiguration.storageKey) private var shortcutRaw=""
    private let accent=Color(red:0.36,green:0.32,blue:0.79)
    private let success=Color(red:0.19,green:0.47,blue:0.38)

    init(store:Workspace,onFinish:@escaping()->Void){
        self.store=store;self.onFinish=onFinish
    }

    var body:some View {
        HStack(spacing:0){
            sidebar
            Divider()
            VStack(spacing:0){
                ScrollView {
                    VStack(alignment:.leading,spacing:22){
                        pageHeading
                        pageContent
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(27)
                }
                Divider()
                footer
            }
        }.frame(width:790,height:555)
            .tint(accent)
            // Escape/closing the overlay cannot silently mark first-run as
            // complete. A visible skip action is always available.
            .interactiveDismissDisabled(true)
            .sheet(item:$panel,onDismiss:{if progress.step == .git || progress.step == .repositories{refreshGit()}}){selection in
                panelView(selection)
            }
            .onAppear{refreshGit()}
    }

    private var sidebar:some View {
        VStack(alignment:.leading,spacing:20){
            HStack(spacing:10){
                Image(nsImage:NSApp.applicationIconImage)
                    .resizable().interpolation(.high).aspectRatio(contentMode:.fit).frame(width:42,height:42)
                VStack(alignment:.leading,spacing:2){
                    Text("Asternod").font(.title3.weight(.semibold))
                    Text("Configuration").font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment:.leading,spacing:5){
                ForEach(OnboardingStep.allCases){step in
                    stepRow(step)
                }
            }
            Spacer(minLength:12)
            Divider()
            HStack(alignment:.top,spacing:8){
                Image(systemName:"lock.shield").font(.caption).foregroundStyle(success)
                Text("Asternod travaille sur tes dépôts locaux. Les connexions et modifications Git sont explicites.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(17).frame(width:216,alignment:.topLeading)
            .frame(maxHeight:.infinity,alignment:.top)
            .background(.bar)
    }

    private func stepBadge(_ step:OnboardingStep,active:Bool,done:Bool)->some View {
        let fill:Color=active ? accent:(done ? success.opacity(0.13):Color.primary.opacity(0.065))
        let ink:Color=active ? .white:.secondary
        return ZStack{
            Circle().fill(fill)
            if done{
                Image(systemName:"checkmark").font(.caption.weight(.semibold)).foregroundStyle(success)
            }else{
                Text(String(step.rawValue+1)).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(ink)
            }
        }.frame(width:26,height:26)
    }

    private func stepRow(_ step:OnboardingStep)->some View {
        let active=step==progress.step
        let done=step.rawValue<progress.step.rawValue
        let weight:Font.Weight=active ? .semibold:.medium
        let ink:Color=active ? .primary:.secondary
        let background:Color=active ? accent.opacity(0.10):.clear
        let spoken="Étape "+String(step.rawValue+1)+", "+step.title+(done ? ", terminée":(active ? ", actuelle":""))
        return HStack(spacing:10){
            stepBadge(step,active:active,done:done)
            VStack(alignment:.leading,spacing:3){
                Text(step.title).font(.subheadline.weight(weight)).foregroundStyle(ink)
                Text(step.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength:0)
        }.padding(.horizontal,8).padding(.vertical,8)
            .background(background,in:RoundedRectangle(cornerRadius:8))
            .accessibilityElement(children:.combine)
            .accessibilityLabel(spoken)
    }

    private var pageHeading:some View {
        VStack(alignment:.leading,spacing:10){
            Text("ÉTAPE "+String(progress.step.rawValue+1)+" SUR "+String(OnboardingStep.allCases.count))
                .font(.caption.weight(.semibold)).tracking(1).foregroundStyle(accent)
            Text(heading).font(.system(size:27,weight:.semibold,design:.rounded))
                .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            Text(description).font(.body).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var heading:String{
        switch progress.step{
        case .welcome:return "Bienvenue sur Asternod"
        case .git:return "Prépare Git"
        case .repositories:return "Ajoute ton premier dépôt"
        case .assistant:return "Un coup de main pour les commits ?"
        case .shortcuts:return "À toi de jouer"
        }
    }
    private var description:String{
        switch progress.step{
        case .welcome:return "Visualise l’historique, inspecte les différences et prépare tes commits dans une interface Git native pour macOS."
        case .git:return "Asternod utilise Git installé sur ton Mac. Tu peux conserver ta configuration ou la modifier explicitement."
        case .repositories:return "Ouvre un projet existant ou clone un nouveau dépôt. Tu peux aussi passer cette étape."
        case .assistant:return "L’assistant de commit est facultatif. Aucun abonnement Asternod, aucun appel ni téléchargement automatique."
        case .shortcuts:return "Retrouve les actions courantes directement au clavier. Tu peux reprendre les étapes de configuration plus tard."
        }
    }

    @ViewBuilder private var pageContent:some View{
        switch progress.step{
        case .welcome:welcome
        case .git:gitPage
        case .repositories:repositoriesPage
        case .assistant:assistantPage
        case .shortcuts:shortcutsPage
        }
    }

    private func detailRow(_ title:String,_ description:String,icon:String)->some View {
        HStack(alignment:.top,spacing:13){
            Image(systemName:icon).font(.system(size:17,weight:.medium))
                .foregroundStyle(accent).frame(width:34,height:34)
                .background(accent.opacity(0.095),in:RoundedRectangle(cornerRadius:8))
            VStack(alignment:.leading,spacing:4){
                Text(title).font(.subheadline.weight(.semibold))
                Text(description).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
        }
    }
    private var welcome:some View {
        VStack(alignment:.leading,spacing:18){
            detailRow("Un graphe, toutes les branches","Explore les commits et compare deux références sans changer ton arbre de travail.",icon:"point.topleft.down.to.point.bottomright.curvepath")
            detailRow("Des modifications sous contrôle","Indexation par fichier ou ligne, stash détaillé et confirmation des opérations importantes.",icon:"square.and.pencil")
            detailRow("Un historique modifiable avec prudence","Prépare un rebase interactif, résous les conflits et retrouve les références de secours.",icon:"arrow.triangle.branch")
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height:1)
            Label("Cette configuration est facultative et réouvrable depuis les réglages.",systemImage:"info.circle")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(16).background(Color.primary.opacity(0.03),in:RoundedRectangle(cornerRadius:10))
    }

    private var gitPage:some View{
        VStack(alignment:.leading,spacing:15){
            VStack(alignment:.leading,spacing:12){
                if gitStatus.isChecking{
                    HStack(spacing:10){ProgressView().controlSize(.small);Text("Détection de Git…").font(.subheadline.weight(.medium))}
                }else if gitStatus.ready{
                    HStack(alignment:.center,spacing:9){
                        Image(systemName:"checkmark.circle.fill").foregroundStyle(success)
                        VStack(alignment:.leading,spacing:3){
                            Text("Git disponible").font(.subheadline.weight(.semibold))
                            Text(gitStatus.version ?? "").font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack(alignment:.top,spacing:9){
                        Image(systemName:gitStatus.identityConfigured ? "checkmark.circle.fill":"person.crop.circle.badge.exclamationmark")
                            .foregroundStyle(gitStatus.identityConfigured ? success:.orange)
                        VStack(alignment:.leading,spacing:4){
                            Text(gitStatus.identityConfigured ? "Identité Git détectée":"Identité Git à vérifier").font(.subheadline.weight(.medium))
                            Text(gitStatus.identityConfigured ? "Tes prochains commits peuvent utiliser la configuration actuelle. Les réglages propres à un dépôt restent prioritaires.":"Un nom et une adresse e-mail sont nécessaires pour créer des commits. Tu peux les définir dans Git ou au niveau de chaque dépôt.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }else{
                    HStack(alignment:.top,spacing:9){
                        Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                        VStack(alignment:.leading,spacing:4){
                            Text("Git non détecté").font(.subheadline.weight(.semibold))
                            Text("Installe Git via les outils Apple ou Homebrew depuis la configuration. Aucune installation n’est lancée sans ton choix.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }
            }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:10))
            HStack{
                Button{panel = .git}label:{Label(gitStatus.ready ? "Configurer Git…":"Installer ou détecter Git…",systemImage:"terminal")}
                    .buttonStyle(.borderedProminent).disabled(store.busy)
                Button{refreshGit()}label:{Label("Actualiser",systemImage:"arrow.clockwise")}
                    .buttonStyle(.bordered).disabled(gitStatus.isChecking || store.busy)
            }
            Text("Les réglages Git existants et l’installation ne sont jamais modifiés par la simple ouverture de cette page.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func repositoryAction(_ title:String,_ detail:String,icon:String,action:@escaping()->Void)->some View{
        Button(action:action){
            HStack(alignment:.center,spacing:12){
                Image(systemName:icon).font(.system(size:19,weight:.medium))
                    .foregroundStyle(accent).frame(width:37,height:37)
                    .background(accent.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:4)
                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.primary.opacity(0.08)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var repositoriesPage:some View{
        VStack(alignment:.leading,spacing:12){
            if !store.repos.isEmpty{
                Label("\(store.repos.count) dépôt(s) dans Asternod",systemImage:"checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(success)
            }
            repositoryAction("Ajouter un dépôt…","Sélectionner un dossier local contenant déjà un projet Git.",icon:"folder.badge.plus"){
                store.chooseFolder(scan:false)
            }.disabled(!gitStatus.ready || store.busy || store.scanning)
            repositoryAction("Cloner un dépôt…","Choisir une adresse et le dossier de destination avant de lancer le clonage.",icon:"arrow.down.to.line"){
                panel = .clone
            }.disabled(!gitStatus.ready || store.busy || store.scanning)
            if store.scanning{ProgressView("Lecture des dossiers…").controlSize(.small)}
            else if store.failed && !store.message.isEmpty{
                Label(store.message,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.orange).lineLimit(3)
            }
            if !gitStatus.ready{
                Button{panel = .git}label:{Label("Configurer Git pour ajouter des dépôts",systemImage:"terminal")}
                    .buttonStyle(.borderless)
            }
            Text("Asternod ne parcourt pas tes dossiers ni ne contacte de serveur tant que tu ne choisis pas de le faire.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func providerDetail(_ choice:CommitAIProvider)->String{
        switch choice.rawValue{
        case "off":return "Assistant désactivé."
        case "openAI":return "API OpenAI, clé personnelle requise."
        case "claude":return "API Anthropic, clé personnelle requise."
        case "ollama":return "Utiliser un modèle Ollama installé."
        case "managedLocal":return "Qwen Coder · 1,12 Go, téléchargement facultatif."
        default:return "Configuration requise avant utilisation."
        }
    }
    private func providerIcon(_ choice:CommitAIProvider)->String{
        switch choice.rawValue{
        case "off":return "nosign"
        case "openAI","claude":return "cloud"
        case "ollama","managedLocal":return "desktopcomputer"
        default:return "sparkles"
        }
    }
    private func providerRow(_ choice:CommitAIProvider)->some View{
        let selected=provider==choice
        return Button{
            // Selecting a provider is a direct, user-initiated preference
            // change. It cannot itself generate a message or install a model.
            provider=choice
        }label:{
            HStack(alignment:.center,spacing:9){
                Image(systemName:providerIcon(choice)).font(.system(size:15,weight:.medium))
                    .foregroundStyle(selected ? accent:.secondary).frame(width:18)
                VStack(alignment:.leading,spacing:3){
                    Text(choice.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                    Text(providerDetail(choice)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength:0)
                Image(systemName:selected ? "checkmark.circle.fill":"circle")
                    .foregroundStyle(selected ? accent:.secondary)
            }.padding(9).frame(maxWidth:.infinity,alignment:.leading)
                .background(selected ? accent.opacity(0.09):Color.primary.opacity(0.025),in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(selected ? accent.opacity(0.45):Color.primary.opacity(0.07)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
    private var assistantPage:some View{
        VStack(alignment:.leading,spacing:10){
            LazyVGrid(columns:[GridItem(.flexible(),spacing:8),GridItem(.flexible(),spacing:8)],alignment:.leading,spacing:8){
                ForEach(CommitAIProvider.allCases){choice in providerRow(choice)}
            }
            HStack{
                if provider == .managedLocal{
                    Button{panel = .localModel}label:{Label("Préparer le modèle local…",systemImage:"desktopcomputer")}.buttonStyle(.borderedProminent).disabled(store.busy)
                    Button{panel = .assistant}label:{Label("Réglages du message",systemImage:"slider.horizontal.3")}.buttonStyle(.bordered).disabled(store.busy)
                }else{
                    Button{panel = .assistant}label:{Label("Configurer l’assistant…",systemImage:"slider.horizontal.3")}.buttonStyle(.bordered).disabled(store.busy)
                }
            }
            if provider != .off{Text("Vérifie la clé ou prépare le modèle avant la première utilisation. Le choix du fournisseur ne déclenche aucune requête.").font(.caption).foregroundStyle(.secondary)}
            Text("L’assistant prépare un texte de commit à partir des changements indexés. Tu relis les données et le message avant chaque utilisation. Les API hébergées peuvent être facturées par leur fournisseur.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func shortcutRow(_ action:ShortcutAction)->some View {
        let binding=ShortcutConfiguration(raw:shortcutRaw).binding(action)
        return HStack(spacing:9){
            Text(action.title).font(.subheadline.weight(.medium))
            Spacer()
            Text(binding.label).font(.system(.caption,design:.monospaced)).fontWeight(.semibold)
                .foregroundStyle(binding.enabled ? .primary:.secondary)
                .padding(.horizontal,8).padding(.vertical,4)
                .background(Color.primary.opacity(0.065),in:RoundedRectangle(cornerRadius:5))
        }.padding(.horizontal,11).padding(.vertical,5)
    }
    private var shortcutsPage:some View{
        VStack(alignment:.leading,spacing:12){
            VStack(spacing:4){
                ForEach([ShortcutAction.palette,.graphSearch,.compare,.interactiveRebase,.stash,.refresh]){action in
                    shortcutRow(action)
                }
            }.padding(.vertical,8).background(Color.primary.opacity(0.03),in:RoundedRectangle(cornerRadius:9))
            Button{panel = .shortcuts}label:{Label("Personnaliser les raccourcis…",systemImage:"keyboard")}
                .buttonStyle(.bordered)
            Text("À essayer : sélectionne une branche dans le graphe, examine les fichiers modifiés, puis prépare un commit. La palette ouvre rapidement les autres actions.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var footer:some View {
        HStack(spacing:10){
            Button("Passer l’introduction"){finish(.skipped)}
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .disabled(store.busy || store.scanning)
            Spacer()
            Button("Précédent"){progress.back()}
                .buttonStyle(.bordered).disabled(!progress.canGoBack || store.busy || store.scanning)
            Button(progress.isLast ? "Terminer":"Continuer"){
                if progress.isLast{finish(.completed)}
                else{progress.advance()}
            }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(store.busy || store.scanning)
        }.padding(.horizontal,20).padding(.vertical,13).background(.bar)
    }

    @ViewBuilder private func panelView(_ selection:OnboardingPanel)->some View {
        if selection == .clone{
            CloneRepositoryView(store:store)
        }else{
            VStack(spacing:0){
                HStack{
                    Text(selection.title).font(.headline)
                    Spacer()
                    Button("Revenir à la configuration"){panel=nil}.disabled(store.busy)
                }.padding(13).background(.bar)
                Divider()
                Group{
                    switch selection{
                    case .git:GitSetupView(store:store)
                    case .assistant:CommitAISettings()
                    case .localModel:ScrollView{ManagedLocalAIView().padding(20).frame(maxWidth:.infinity,alignment:.leading)}
                    case .shortcuts:ShortcutSettingsView()
                    case .clone:EmptyView()
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }.frame(width:670,height:495).interactiveDismissDisabled(store.busy)
        }
    }
    private func refreshGit(){
        let token=UUID();gitToken=token;gitStatus = .checking
        Task{
            let value=await Task.detached(priority:.utility){OnboardingGitStatus.probe()}.value
            guard gitToken==token else{return}
            gitStatus=value
        }
    }
    private func finish(_ disposition:OnboardingDisposition){
        guard !store.busy,!store.scanning else{return}
        OnboardingState.record(disposition)
        onFinish()
    }
}
