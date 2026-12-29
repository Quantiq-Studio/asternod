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
        return configAlert.alert("Installer Git avec Homebrew ?",isPresented:$installConfirm){
            Button("Annuler",role:.cancel){}
            Button("Installer Git"){install()}
        }message:{
            Text("Homebrew téléchargera et installera le paquet Git et ses dépendances officielles. Aucun autre réglage Git ne sera modifié automatiquement.")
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
        let title=request.value == nil ? "Effacer le réglage Git ?":"Modifier le réglage Git ?"
        var parts:[String]=[request.field.key,request.scope.title]
        if request.scope == .local{parts.append(request.repo)}
        parts.append(request.value ?? "La valeur héritée sera utilisée.")
        if request.expected.count>1{parts.append("Toutes les valeurs de cette clé seront remplacées.")}
        return Alert(title:Text(title),message:Text(parts.joined(separator:"\n")),primaryButton:.default(Text("Enregistrer"),action:{apply(request)}),secondaryButton:.cancel())
    }
    private var installationSection: some View {
        Section("Installation Git"){
            HStack{Image(systemName:version.isEmpty ? "exclamationmark.triangle":"checkmark.circle.fill").foregroundStyle(version.isEmpty ? .orange:.green);Text(version.isEmpty ? (loading ? "Détection…":"Git non disponible"):version).font(.subheadline.weight(.medium));Spacer();Button("Détecter"){reload()}.disabled(loading || installing)}
            Picker("Exécutable Git",selection:$preferred){
                Text("Automatique (recommandé)").tag("automatic")
                ForEach(installations){entry in Text(entry.label+" · "+entry.path).tag(entry.path)}
                if preferred != "automatic" && !installations.contains(where:{$0.path==preferred}){Text("Installation introuvable").tag(preferred)}
            }.disabled(store.busy || installing)
            if let path=GitInstallation.resolve(preferred:preferred){Text(path).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)}
            if version.isEmpty && !loading{
                if GitInstallation.brew != nil{Button("Installer Git avec Homebrew…"){installConfirm=true}.disabled(installing || store.busy)}
                Button("Installer les outils Git d’Apple"){do{try GitInstaller.requestAppleTools();status="Terminez l’installation Apple puis cliquez sur Détecter."}catch{self.error=error.localizedDescription}}.disabled(installing || store.busy)
            }
            if installing{ProgressView("Installation Git en cours…")}
            if !status.isEmpty{Text(status).font(.caption).foregroundStyle(.secondary)}
            if !error.isEmpty{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
        }
    }
    private var configurationSection: some View {
        Section("Configuration Git"){
            Picker("Portée",selection:$scope){ForEach(GitConfigScope.allCases,id:\.self){scope in Text(scope.title).tag(scope)}}.pickerStyle(.segmented).disabled(installing || store.busy)
            if scope == .local{Text(store.selected ?? "Aucun dépôt sélectionné").font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)}
            Text("Les réglages locaux prennent priorité sur les réglages globaux. Aucun identifiant secret ou jeton n’est affiché.").font(.caption).foregroundStyle(.secondary)
            if loading{ProgressView("Lecture de la configuration…")}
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
                        Text("Non défini / hérité").tag("")
                        ForEach(options,id:\.self){option in Text(option).tag(option)}
                        if let text=drafts[field.key],!text.isEmpty,!options.contains(text){Text("Actuel : "+text).tag(text)}
                    }.labelsHidden().frame(maxWidth:200)
                }else{
                    TextField(field.title,text:draft).textFieldStyle(.roundedBorder).frame(maxWidth:245)
                }
                Button("OK"){propose(field,clear:false)}.disabled(!canSave)
                Button{propose(field,clear:true)}label:{Image(systemName:"arrow.uturn.backward")}.buttonStyle(.borderless).help("Effacer la valeur définie dans cette portée").disabled(!canClear)
            }
            if let value{Text(value.direct.isEmpty ? "Hérité : \(value.effective ?? "non défini")":value.direct.count>1 ? "Plusieurs valeurs définies · enregistrer les remplacera":"Défini dans cette portée").font(.caption2).foregroundStyle(.secondary)}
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
                if version.isEmpty{return(list,"",.failure(GitFailure(message:"Détectez ou installez Git avant de modifier sa configuration.")))}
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
            switch result{case .success:status="Configuration Git enregistrée.";reload();store.refresh()
            case .failure(let e):error=e.localizedDescription}
        }
    }
    func install(){
        guard !store.busy,!installing else{return};installing=true;store.busy=true;error="";status=""
        Task{let result=await Task.detached(priority:.userInitiated){Result{try GitInstaller.brewInstall()}}.value
            installing=false;store.busy=false
            switch result{case .success:preferred="automatic";status="Git est installé.";reload();store.refresh();store.refreshSummaries()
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
            HStack(spacing:10){Image(systemName:"arrow.down.to.line.circle.fill").font(.system(size:28)).foregroundStyle(.green);VStack(alignment:.leading,spacing:2){Text("Cloner un dépôt").font(.title2.weight(.semibold));Text("Un nouveau dossier sera créé sans écraser un dossier existant.").font(.caption).foregroundStyle(.secondary)}}
            Form{
                TextField("Adresse HTTPS, SSH ou locale",text:$remote).textFieldStyle(.roundedBorder)
                HStack{Text("Dossier parent");Spacer();Text(folder.isEmpty ? "Choisir…":folder).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary);Button("Choisir"){chooseFolder()}.disabled(running)}
                TextField("Nom du dossier",text:$name,prompt:Text(actualName.isEmpty ? "nom-du-dépôt":actualName))
                TextField("Branche (facultatif)",text:$branch,prompt:Text("Branche par défaut"))
                Toggle("Clonage superficiel (un seul commit)",isOn:$shallow)
            }.disabled(running)
            if !actualName.isEmpty && !folder.isEmpty{Text(URL(fileURLWithPath:folder).appendingPathComponent(actualName).path).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)}
            Text("Asternod utilise les identifiants Git et SSH déjà configurés sur ce Mac. Ne collez pas de mot de passe ou jeton dans l’adresse.").font(.caption).foregroundStyle(.secondary)
            if !error.isEmpty{ScrollView{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}.frame(maxHeight:95)}
            HStack{if running{ProgressView().controlSize(.small);Text("Clonage en cours…").font(.caption)};Spacer();Button(running ? "Fermer après le clonage":"Annuler"){dismiss()}.disabled(running);Button("Cloner"){clone()}.buttonStyle(.borderedProminent).disabled(running || store.busy || remote.isEmpty || actualName.isEmpty || folder.isEmpty)}
        }.padding(20).frame(width:610).interactiveDismissDisabled(running)
            .onAppear{if let selected=store.selected{folder=URL(fileURLWithPath:selected).deletingLastPathComponent().path}else{folder=GitInstallation.home}}
    }
    func chooseFolder(){
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;panel.prompt="Choisir";panel.directoryURL=URL(fileURLWithPath:folder,isDirectory:true)
        panel.begin{response in if response == .OK,let url=panel.url{folder=url.path}}
    }
    func clone(){
        do{
            let plan=try ClonePlan.make(remote:remote,parent:folder,name:actualName,branch:branch,shallow:shallow)
            guard !store.busy else{return};running=true;store.busy=true;error="";store.message="Clonage \(plan.name)…"
            Task{let result=await Task.detached(priority:.userInitiated){Result{try plan.execute()}}.value
                running=false;store.busy=false
                switch result{case .success(let path):store.select(path);store.message="Dépôt cloné : \(plan.name)";store.failed=false;dismiss()
                case .failure(let e):error=e.localizedDescription;store.message="Clonage : à vérifier.";store.failed=true}
            }
        }catch{self.error=error.localizedDescription}
    }
}

