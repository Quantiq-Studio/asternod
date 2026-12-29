import SwiftUI
import AppKit

private enum OnboardingPanel:String,Identifiable {
    case git,clone,assistant,localModel,shortcuts
    var id:String{rawValue}
    var title:String{
        switch self{
        case .git:return L10n.text("Configuration Git", "Git configuration")
        case .clone:return L10n.text("Cloner un dépôt", "Clone repository")
        case .assistant:return L10n.text("Assistant de commit", "Commit assistant")
        case .localModel:return L10n.text("Installer l’IA locale", "Install local AI")
        case .shortcuts:return L10n.text("Raccourcis", "Shortcuts")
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
                    Text(L10n.text("Configuration", "Setup")).font(.caption).foregroundStyle(.secondary)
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
                Text(L10n.text("Asternod travaille sur tes dépôts locaux. Les connexions et modifications Git sont explicites.", "Asternod works with your local repositories. Git connections and changes are explicit."))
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
        let spoken=L10n.text("Étape ", "Step ")+String(step.rawValue+1)+", "+step.title+(done ? L10n.text(", terminée", ", completed"):(active ? ", actuelle":""))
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
            Text(L10n.text("ÉTAPE ", "STEP ")+String(progress.step.rawValue+1)+" SUR "+String(OnboardingStep.allCases.count))
                .font(.caption.weight(.semibold)).tracking(1).foregroundStyle(accent)
            Text(heading).font(.system(size:27,weight:.semibold,design:.rounded))
                .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            Text(description).font(.body).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var heading:String{
        switch progress.step{
        case .welcome:return L10n.text("Bienvenue sur Asternod", "Welcome to Asternod")
        case .git:return L10n.text("Prépare Git", "Set up Git")
        case .repositories:return L10n.text("Ajoute ton premier dépôt", "Add your first repository")
        case .assistant:return L10n.text("Un coup de main pour les commits ?", "Need a hand with commits?")
        case .shortcuts:return L10n.text("À toi de jouer", "Your turn")
        }
    }
    private var description:String{
        switch progress.step{
        case .welcome:return L10n.text("Visualise l’historique, inspecte les différences et prépare tes commits dans une interface Git native pour macOS.", "Visualize history, inspect differences and prepare commits in a native macOS Git interface.")
        case .git:return L10n.text("Asternod utilise Git installé sur ton Mac. Tu peux conserver ta configuration ou la modifier explicitement.", "Asternod uses Git installed on your Mac. Keep or explicitly change your configuration.")
        case .repositories:return L10n.text("Ouvre un projet existant ou clone un nouveau dépôt. Tu peux aussi passer cette étape.", "Open an existing project or clone a new repository. You can also skip this step.")
        case .assistant:return L10n.text("L’assistant de commit est facultatif. Aucun abonnement Asternod, aucun appel ni téléchargement automatique.", "The commit assistant is optional. No Asternod subscription, automatic calls or downloads.")
        case .shortcuts:return L10n.text("Retrouve les actions courantes directement au clavier. Tu peux reprendre les étapes de configuration plus tard.", "Use keyboard shortcuts for common actions. Resume setup later.")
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
            detailRow(L10n.text("Un graphe, toutes les branches", "One graph, all branches"),L10n.text("Explore les commits et compare deux références sans changer ton arbre de travail.", "Explore commits and compare references without changing your working tree."),icon:"point.topleft.down.to.point.bottomright.curvepath")
            detailRow(L10n.text("Des modifications sous contrôle", "Changes under control"),L10n.text("Indexation par fichier ou ligne, stash détaillé et confirmation des opérations importantes.", "Stage by file or line, preview stashes and confirm important operations."),icon:"square.and.pencil")
            detailRow(L10n.text("Un historique modifiable avec prudence", "Rewrite history carefully"),L10n.text("Prépare un rebase interactif, résous les conflits et retrouve les références de secours.", "Prepare an interactive rebase, resolve conflicts and find backup references."),icon:"arrow.triangle.branch")
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height:1)
            Label(L10n.text("Cette configuration est facultative et réouvrable depuis les réglages.", "Setup is optional and can be reopened in Settings."),systemImage:"info.circle")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(16).background(Color.primary.opacity(0.03),in:RoundedRectangle(cornerRadius:10))
    }

    private var gitPage:some View{
        VStack(alignment:.leading,spacing:15){
            VStack(alignment:.leading,spacing:12){
                if gitStatus.isChecking{
                    HStack(spacing:10){ProgressView().controlSize(.small);Text(L10n.text("Détection de Git…", "Detecting Git…")).font(.subheadline.weight(.medium))}
                }else if gitStatus.ready{
                    HStack(alignment:.center,spacing:9){
                        Image(systemName:"checkmark.circle.fill").foregroundStyle(success)
                        VStack(alignment:.leading,spacing:3){
                            Text(L10n.text("Git disponible", "Git available")).font(.subheadline.weight(.semibold))
                            Text(gitStatus.version ?? "").font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack(alignment:.top,spacing:9){
                        Image(systemName:gitStatus.identityConfigured ? "checkmark.circle.fill":"person.crop.circle.badge.exclamationmark")
                            .foregroundStyle(gitStatus.identityConfigured ? success:.orange)
                        VStack(alignment:.leading,spacing:4){
                            Text(gitStatus.identityConfigured ? L10n.text("Identité Git détectée", "Git identity detected"):L10n.text("Identité Git à vérifier", "Check Git identity")).font(.subheadline.weight(.medium))
                            Text(gitStatus.identityConfigured ? L10n.text("Tes prochains commits peuvent utiliser la configuration actuelle. Les réglages propres à un dépôt restent prioritaires.", "Your next commits can use the current configuration. Repository-specific settings take precedence."):L10n.text("Un nom et une adresse e-mail sont nécessaires pour créer des commits. Tu peux les définir dans Git ou au niveau de chaque dépôt.", "A name and email address are needed to create commits. Define them globally in Git or per repository."))
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }else{
                    HStack(alignment:.top,spacing:9){
                        Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                        VStack(alignment:.leading,spacing:4){
                            Text(L10n.text("Git non détecté", "Git not detected")).font(.subheadline.weight(.semibold))
                            Text(L10n.text("Installe Git via les outils Apple ou Homebrew depuis la configuration. Aucune installation n’est lancée sans ton choix.", "Install Git via Apple tools or Homebrew from setup. No installation starts without your choice."))
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }
            }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:10))
            HStack{
                Button{panel = .git}label:{Label(gitStatus.ready ? L10n.text("Configurer Git…", "Set up Git…"):L10n.text("Installer ou détecter Git…", "Install or detect Git…"),systemImage:"terminal")}
                    .buttonStyle(.borderedProminent).disabled(store.busy)
                Button{refreshGit()}label:{Label(L10n.text("Actualiser", "Refresh"),systemImage:"arrow.clockwise")}
                    .buttonStyle(.bordered).disabled(gitStatus.isChecking || store.busy)
            }
            Text(L10n.text("Les réglages Git existants et l’installation ne sont jamais modifiés par la simple ouverture de cette page.", "Opening this page never changes existing Git settings or installation."))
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
                Label(L10n.text("\(store.repos.count) dépôt(s) dans Asternod", "\(store.repos.count) repository(s) in Asternod"),systemImage:"checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(success)
            }
            repositoryAction(L10n.text("Ajouter un dépôt…", "Add repository…"),L10n.text("Sélectionner un dossier local contenant déjà un projet Git.", "Select a local folder that already contains a Git project."),icon:"folder.badge.plus"){
                store.chooseFolder(scan:false)
            }.disabled(!gitStatus.ready || store.busy || store.scanning)
            repositoryAction(L10n.text("Cloner un dépôt…", "Clone repository…"),L10n.text("Choisir une adresse et le dossier de destination avant de lancer le clonage.", "Choose an address and destination folder before cloning."),icon:"arrow.down.to.line"){
                panel = .clone
            }.disabled(!gitStatus.ready || store.busy || store.scanning)
            if store.scanning{ProgressView(L10n.text("Lecture des dossiers…", "Reading folders…")).controlSize(.small)}
            else if store.failed && !store.message.isEmpty{
                Label(store.message,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.orange).lineLimit(3)
            }
            if !gitStatus.ready{
                Button{panel = .git}label:{Label(L10n.text("Configurer Git pour ajouter des dépôts", "Set up Git to add repositories"),systemImage:"terminal")}
                    .buttonStyle(.borderless)
            }
            Text(L10n.text("Asternod ne parcourt pas tes dossiers ni ne contacte de serveur tant que tu ne choisis pas de le faire.", "Asternod does not scan your folders or contact a server unless you choose to."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func providerDetail(_ choice:CommitAIProvider)->String{
        switch choice.rawValue{
        case "off":return L10n.text("Assistant désactivé.", "Assistant disabled.")
        case "openAI":return L10n.text("API OpenAI, clé personnelle requise.", "OpenAI API, personal API key required.")
        case "claude":return L10n.text("API Anthropic, clé personnelle requise.", "Anthropic API, personal API key required.")
        case "ollama":return L10n.text("Utiliser un modèle Ollama installé.", "Use an installed Ollama model.")
        case "managedLocal":return L10n.text("Qwen Coder · 1,12 Go, téléchargement facultatif.", "Qwen Coder · 1.12 GB, optional download.")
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
                    Button{panel = .localModel}label:{Label(L10n.text("Préparer le modèle local…", "Prepare local model…"),systemImage:"desktopcomputer")}.buttonStyle(.borderedProminent).disabled(store.busy)
                    Button{panel = .assistant}label:{Label(L10n.text("Réglages du message", "Message settings"),systemImage:"slider.horizontal.3")}.buttonStyle(.bordered).disabled(store.busy)
                }else{
                    Button{panel = .assistant}label:{Label(L10n.text("Configurer l’assistant…", "Configure assistant…"),systemImage:"slider.horizontal.3")}.buttonStyle(.bordered).disabled(store.busy)
                }
            }
            if provider != .off{Text(L10n.text("Vérifie la clé ou prépare le modèle avant la première utilisation. Le choix du fournisseur ne déclenche aucune requête.", "Check your API key or prepare the model before first use. Selecting a provider sends no request.")).font(.caption).foregroundStyle(.secondary)}
            Text(L10n.text("L’assistant prépare un texte de commit à partir des changements indexés. Tu relis les données et le message avant chaque utilisation. Les API hébergées peuvent être facturées par leur fournisseur.", "The assistant drafts commit text from staged changes. Review data and the message before each use. Hosted APIs may incur provider charges."))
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
            Button{panel = .shortcuts}label:{Label(L10n.text("Personnaliser les raccourcis…", "Customize shortcuts…"),systemImage:"keyboard")}
                .buttonStyle(.bordered)
            Text(L10n.text("À essayer : sélectionne une branche dans le graphe, examine les fichiers modifiés, puis prépare un commit. La palette ouvre rapidement les autres actions.", "Try selecting a branch in the graph, inspecting modified files, then preparing a commit. The palette opens other actions quickly."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var footer:some View {
        HStack(spacing:10){
            Button(L10n.text("Passer l’introduction", "Skip introduction")){finish(.skipped)}
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .disabled(store.busy || store.scanning)
            Spacer()
            Button(L10n.text("Précédent", "Back")){progress.back()}
                .buttonStyle(.bordered).disabled(!progress.canGoBack || store.busy || store.scanning)
            Button(progress.isLast ? L10n.text("Terminer", "Finish"):L10n.text("Continuer", "Continue")){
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
                    Button(L10n.text("Revenir à la configuration", "Back to setup")){panel=nil}.disabled(store.busy)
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
