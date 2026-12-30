import SwiftUI
import AppKit

struct GitSetupView:View {
    @ObservedObject var store:Workspace
    @AppStorage("arborGitExecutable") private var preferred="automatic"
    @State private var installations:[GitExecutable]=[]
    @State private var version=""
    @State private var scope:GitConfigScope = .global
    @State private var values:[String:GitConfigValue]=[:]
    @State private var drafts:[String:String]=[:]
    @State private var error=""
    @State private var status=""
    @State private var loading=false
    @State private var token=UUID()
    @State private var change:GitConfigChange?
    @State private var installConfirm=false
    @State private var installing=false
    private var repo:String{scope == .local ? (store.selected ?? GitInstallation.home):GitInstallation.home}
    var body:some View {
        let configAlert = AnyView(observedForm.alert(item:$change){request in makeConfigAlert(request)})
        return configAlert.alert(L10n.text("Installer Git avec Homebrew ?", "Install Git with Homebrew?"),isPresented:$installConfirm){
            Button(L10n.text("Annuler", "Cancel"),role:.cancel){}
            Button(L10n.text("Installer Git", "Install Git")){install()}
        }message:{
            Text(L10n.text("Homebrew téléchargera et installera le paquet Git et ses dépendances officielles. Aucun autre réglage Git ne sera modifié automatiquement.", "Homebrew will download and install Git and its official dependencies. No other Git setting changes automatically."))
        }
    }
    private var observedForm: some View{
        Form{installationSection;configurationSection}.formStyle(.grouped)
            .onAppear{reload()}
            .onChange(of:scope){_,_ in reload()}
            .onChange(of:store.selected){_,_ in if scope == .local{reload()}}
            .onChange(of:preferred){_,_ in reload();store.refresh();store.refreshSummaries()}
    }
    private func makeConfigAlert(_ request:GitConfigChange)->Alert{
        let title=request.value == nil ? L10n.text("Effacer le réglage Git ?", "Clear Git setting?"):L10n.text("Modifier le réglage Git ?", "Change Git setting?")
        var parts:[String]=[request.field.key,request.scope.title]
        if request.scope == .local{parts.append(request.repo)}
        parts.append(request.value ?? L10n.text("La valeur héritée sera utilisée.", "Inherited value will be used."))
        if request.expected.count>1{parts.append(L10n.text("Toutes les valeurs de cette clé seront remplacées.", "All values for this key will be replaced."))}
        return Alert(title:Text(title),message:Text(parts.joined(separator:"\n")),primaryButton:.default(Text(L10n.text("Enregistrer", "Save")),action:{apply(request)}),secondaryButton:.cancel())
    }
    private var installationSection: some View {
        Section(L10n.text("Installation Git", "Git installation")){
            HStack{Image(systemName:version.isEmpty ? "exclamationmark.triangle":"checkmark.circle.fill").foregroundStyle(version.isEmpty ? .orange:.green);Text(version.isEmpty ? (loading ? L10n.text("Détection…", "Detecting…"):"Git non disponible"):version).font(.subheadline.weight(.medium));Spacer();Button(L10n.text("Détecter", "Detect")){reload()}.disabled(loading || installing)}
            Picker(L10n.text("Exécutable Git", "Git executable"),selection:$preferred){
                Text(L10n.text("Automatique (recommandé)", "Automatic (recommended)")).tag("automatic")
                ForEach(installations){entry in Text(entry.label+" · "+entry.path).tag(entry.path)}
                if preferred != "automatic" && !installations.contains(where:{$0.path==preferred}){Text(L10n.text("Installation introuvable", "Installation not found")).tag(preferred)}
            }.disabled(store.busy || installing)
            if let path=GitInstallation.resolve(preferred:preferred){Text(path).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)}
            if version.isEmpty && !loading{
                if GitInstallation.brew != nil{Button(L10n.text("Installer Git avec Homebrew…", "Install Git with Homebrew…")){installConfirm=true}.disabled(installing || store.busy)}
                Button(L10n.text("Installer les outils Git d’Apple", "Install Apple Git tools")){do{try GitInstaller.requestAppleTools();status=L10n.text("Terminez l’installation Apple puis cliquez sur Détecter.", "Finish Apple installation then click Detect.")}catch{self.error=error.localizedDescription}}.disabled(installing || store.busy)
            }
            if installing{ProgressView(L10n.text("Installation Git en cours…", "Installing Git…"))}
            if !status.isEmpty{Text(status).font(.caption).foregroundStyle(.secondary)}
            if !error.isEmpty{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
        }
    }
    private var configurationSection: some View {
        Section(L10n.text("Configuration Git", "Git configuration")){
            Picker(L10n.text("Portée", "Scope"),selection:$scope){ForEach(GitConfigScope.allCases,id:\.self){scope in Text(scope.title).tag(scope)}}.pickerStyle(.segmented).disabled(installing || store.busy)
            if scope == .local{Text(store.selected ?? L10n.text("Aucun dépôt sélectionné", "No repository selected")).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)}
            Text(L10n.text("Les réglages locaux prennent priorité sur les réglages globaux. Aucun identifiant secret ou jeton n’est affiché.", "Local settings override global settings. No secret credentials or tokens are shown.")).font(.caption).foregroundStyle(.secondary)
            if loading{ProgressView(L10n.text("Lecture de la configuration…", "Reading configuration…"))}
            ForEach(GitConfigField.fields){field in configRow(field)}
        }
    }
    private func configRow(_ field: GitConfigField) -> some View {
        let value=values[field.key]
        let draft=Binding<String>(get:{drafts[field.key] ?? ""},set:{drafts[field.key]=$0})
        let canEdit = !loading && !installing && !store.busy
        let unchanged = value?.direct.count == 1 && value?.direct.first == drafts[field.key]
        let canSave = canEdit && value != nil && !draft.wrappedValue.isEmpty && !unchanged
        let canClear = canEdit && value?.direct.isEmpty == false
        return VStack(alignment:.leading,spacing:6){
            HStack(alignment:.center){
                Text(field.title).font(.subheadline.weight(.medium))
                Spacer(minLength:6)
                if let options=field.options{
                    Picker(field.title,selection:draft){
                        Text(L10n.text("Non défini / hérité", "Unset / inherited")).tag("")
                        ForEach(options,id:\.self){option in Text(option).tag(option)}
                        if let text=drafts[field.key],!text.isEmpty,!options.contains(text){Text(L10n.text("Actuel : ", "Current: ")+text).tag(text)}
                    }.labelsHidden().frame(maxWidth:200)
                }else{
                    TextField(field.title,text:draft).textFieldStyle(.roundedBorder).frame(maxWidth:245)
                }
                Button(L10n.text("OK", "OK")){propose(field,clear:false)}.disabled(!canSave)
                Button{propose(field,clear:true)}label:{Image(systemName:"arrow.uturn.backward")}.buttonStyle(.borderless).disabled(!canClear).iconHelp(L10n.text("Effacer la valeur définie dans cette portée", "Clear value set at this scope"))
            }
            if let value{Text(value.direct.isEmpty ? "Hérité : \(value.effective ?? "non défini")":value.direct.count>1 ? L10n.text("Plusieurs valeurs définies · enregistrer les remplacera", "Multiple values defined · saving replaces them"):L10n.text("Défini dans cette portée", "Set at this scope")).font(.caption2).foregroundStyle(.secondary)}
            Text(field.detail).font(.caption2).foregroundStyle(.secondary)
        }.disabled(scope == .local && store.selected==nil)
    }
    func reload(){
        let next=UUID();token=next;loading=true;error="";let target=repo,sc=scope,choice=preferred
        Task{
            let result=await Task.detached(priority:.utility){()->([GitExecutable],String,Result<[String:GitConfigValue],Error>) in
                let list=GitInstallation.candidates().filter{Git.run(GitInstallation.home,["--version"],read:true,executable:$0.path).ok}
                let current=GitInstallation.resolve(preferred:choice).flatMap{p in list.first(where:{$0.path==p})}
                let version=current.map{Git.run(GitInstallation.home,["--version"],read:true,executable:$0.path).trimmed} ?? ""
                if version.isEmpty{return(list,"",.failure(GitFailure(message:L10n.text("Détectez ou installez Git avant de modifier sa configuration.", "Detect or install Git before changing configuration."))))}
                return(list,version,Result{try GitConfigStore.load(scope:sc,repo:target)})
            }.value
            guard token==next else{return};loading=false;installations=result.0;version=result.1
            switch result.2{case .success(let entries):values=entries;drafts=entries.mapValues{$0.direct.first ?? ""}
            case .failure(let e):values=[:];drafts=[:];error=e.localizedDescription}
        }
    }
    func propose(_ field:GitConfigField,clear:Bool){
        guard let old=values[field.key],!store.busy,!loading else{return}
        change=GitConfigChange(field:field,scope:scope,repo:repo,expected:old.direct,value:clear ? nil:drafts[field.key])
    }
    func apply(_ request:GitConfigChange){
        guard !store.busy,!installing else{return};store.busy=true;status="";error=""
        Task{let result=await Task.detached(priority:.userInitiated){Result{try GitConfigStore.apply(request)}}.value
            store.busy=false
            switch result{case .success:status=L10n.text("Configuration Git enregistrée.", "Git configuration saved.");reload();store.refresh()
            case .failure(let e):error=e.localizedDescription}
        }
    }
    func install(){
        guard !store.busy,!installing else{return};installing=true;store.busy=true;error="";status=""
        Task{let result=await Task.detached(priority:.userInitiated){Result{try GitInstaller.brewInstall()}}.value
            installing=false;store.busy=false
            switch result{case .success:preferred="automatic";status=L10n.text("Git est installé.", "Git is installed.");reload();store.refresh();store.refreshSummaries()
            case .failure(let e):error=e.localizedDescription}
        }
    }
}
struct CloneRepositoryView:View {
    @ObservedObject var store:Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var remote=""
    @State private var folder=""
    @State private var name=""
    @State private var branch=""
    @State private var shallow=false
    @State private var error=""
    @State private var running=false
    var actualName:String{name.isEmpty ? ClonePlan.suggestedName(remote):name}
    var body:some View{
        VStack(alignment:.leading,spacing:15){
            HStack(spacing:10){Image(systemName:"arrow.down.to.line.circle.fill").font(.system(size:28)).foregroundStyle(.green);VStack(alignment:.leading,spacing:2){Text(L10n.text("Cloner un dépôt", "Clone repository")).font(.title2.weight(.semibold));Text(L10n.text("Un nouveau dossier sera créé sans écraser un dossier existant.", "A new folder will be created without overwriting existing folders.")).font(.caption).foregroundStyle(.secondary)}}
            Form{
                TextField(L10n.text("Adresse HTTPS, SSH ou locale", "HTTPS, SSH or local address"),text:$remote).textFieldStyle(.roundedBorder)
                HStack{Text(L10n.text("Dossier parent", "Parent folder"));Spacer();Text(folder.isEmpty ? L10n.text("Choisir…", "Choose…"):folder).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary);Button(L10n.text("Choisir", "Choose")){chooseFolder()}.disabled(running)}
                TextField(L10n.text("Nom du dossier", "Folder name"),text:$name,prompt:Text(actualName.isEmpty ? "nom-du-dépôt":actualName))
                TextField(L10n.text("Branche (facultatif)", "Branch (optional)"),text:$branch,prompt:Text(L10n.text("Branche par défaut", "Default branch")))
                Toggle(L10n.text("Clonage superficiel (un seul commit)", "Shallow clone (one commit)"),isOn:$shallow)
            }.disabled(running)
            if !actualName.isEmpty && !folder.isEmpty{Text(URL(fileURLWithPath:folder).appendingPathComponent(actualName).path).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)}
            Text(L10n.text("Asternod utilise les identifiants Git et SSH déjà configurés sur ce Mac. Ne collez pas de mot de passe ou jeton dans l’adresse.", "Asternod uses Git and SSH credentials already configured on this Mac. Do not paste passwords or tokens into the address.")).font(.caption).foregroundStyle(.secondary)
            if !error.isEmpty{ScrollView{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}.frame(maxHeight:95)}
            HStack{if running{ProgressView().controlSize(.small);Text(L10n.text("Clonage en cours…", "Cloning…")).font(.caption)};Spacer();Button(running ? L10n.text("Fermer après le clonage", "Close after clone"):L10n.text("Annuler", "Cancel")){dismiss()}.disabled(running);Button(L10n.text("Cloner", "Clone")){clone()}.buttonStyle(.borderedProminent).disabled(running || store.busy || remote.isEmpty || actualName.isEmpty || folder.isEmpty)}
        }.padding(20).frame(width:610).interactiveDismissDisabled(running)
            .onAppear{if let selected=store.selected{folder=URL(fileURLWithPath:selected).deletingLastPathComponent().path}else{folder=GitInstallation.home}}
    }
    func chooseFolder(){
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;panel.prompt=L10n.text("Choisir", "Choose");panel.directoryURL=URL(fileURLWithPath:folder,isDirectory:true)
        panel.begin{response in if response == .OK,let url=panel.url{folder=url.path}}
    }
    func clone(){
        do{
            let plan=try ClonePlan.make(remote:remote,parent:folder,name:actualName,branch:branch,shallow:shallow)
            guard !store.busy else{return};running=true;store.busy=true;error="";store.message=L10n.text("Clonage \(plan.name)…", "Cloning \(plan.name)…")
            Task{let result=await Task.detached(priority:.userInitiated){Result{try plan.execute()}}.value
                running=false;store.busy=false
                switch result{case .success(let path):store.select(path);store.message=L10n.text("Dépôt cloné : \(plan.name)", "Repository cloned: \(plan.name)");store.failed=false;dismiss()
                case .failure(let e):error=e.localizedDescription;store.message=L10n.text("Clonage : à vérifier.", "Clone needs review.");store.failed=true}
            }
        }catch{self.error=error.localizedDescription}
    }
}

