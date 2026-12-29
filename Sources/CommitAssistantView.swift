import SwiftUI

struct CommitAISettings:View {
    @AppStorage("commitAIProvider") private var provider:CommitAIProvider = .off
    @AppStorage("commitAIOpenAIModel") private var openAIModel="gpt-6.1-terra"
    @AppStorage("commitAIOllamaModel") private var ollamaModel=""
    @AppStorage("commitAILanguage") private var language="English"
    @AppStorage("commitAIConventional") private var conventional=true
    @State private var key=""
    @State private var saved=false
    @State private var notice=""
    var body:some View {
        Form{
            Section("Fournisseur"){
                Picker("Assistant de commit",selection:$provider){ForEach(CommitAIProvider.allCases){p in Text(p.title).tag(p)}}
                if provider == .openAI{
                    TextField("Modèle OpenAI",text:$openAIModel)
                    SecureField("Clé API OpenAI",text:$key)
                    HStack{Text(saved ? "Clé dans le Trousseau":"Aucune clé enregistrée").foregroundStyle(.secondary);Spacer();Button("Enregistrer"){do{try CommitAIKeychain.save(key);key="";saved=true;notice="Clé enregistrée."}catch{notice=error.localizedDescription}}.disabled(key.isEmpty);Button("Retirer"){do{try CommitAIKeychain.remove();saved=false;key="";notice="Clé retirée."}catch{notice=error.localizedDescription}}.disabled(!saved)}
                    Link("Gérer mes clés API et ma facturation OpenAI",destination:URL(string:"https://platform.openai.com/api-keys")!)
                    Text("L’API est facturée séparément de ChatGPT. Aucun abonnement Asternod.").font(.caption).foregroundStyle(.secondary)
                }else if provider == .ollama{
                    TextField("Nom du modèle installé",text:$ollamaModel,prompt:Text("ex. qwen3:8b"))
                    Text("Serveur 127.0.0.1:11434. Installez un modèle local et désactivez les fonctionnalités cloud d’Ollama si vous exigez un traitement entièrement local. Asternod ne télécharge aucun modèle.").font(.caption).foregroundStyle(.secondary)
                    Link("Configuration Ollama",destination:URL(string:"https://docs.ollama.com/faq")!)
                }
                if !notice.isEmpty{Text(notice).font(.caption).foregroundStyle(.secondary)}
            }
            Section("Message de commit"){
                Picker("Langue",selection:$language){Text("Anglais").tag("English");Text("Français").tag("Français")}
                Toggle("Utiliser Conventional Commits",isOn:$conventional)
                Text("L’assistant analyse le vrai diff des changements indexés pour proposer un titre. Aucune description à rédiger. Vous relisez les données transmises avant chaque requête ; aucun commit automatique.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped).onAppear{saved=CommitAIKeychain.exists()}
    }
}
struct CommitAssistantRequest:Identifiable {let id=UUID();let repo:String}
struct CommitAssistantView:View {
    let request:CommitAssistantRequest
    let onAccept:(String)->Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("commitAIProvider") private var provider:CommitAIProvider = .off
    @AppStorage("commitAIOpenAIModel") private var openAIModel="gpt-6.1-terra"
    @AppStorage("commitAIOllamaModel") private var ollamaModel=""
    @AppStorage("commitAILanguage") private var language="English"
    @AppStorage("commitAIConventional") private var conventional=true
    @State private var draft:CommitAIInput?
    @State private var preview=""
    @State private var includePatch=CommitAIInput.defaultIncludePatch
    @State private var loading=true
    @State private var busy=false
    @State private var suggestion=""
    @State private var error=""
    private var model:String{provider == .openAI ? openAIModel:ollamaModel}
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            header
            if loading{ProgressView("Lecture de l’index…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let draft{
                payload(draft)
                if !suggestion.isEmpty{VStack(alignment:.leading,spacing:6){Text("Proposition modifiable").font(.caption.weight(.semibold));TextField("Titre",text:$suggestion).textFieldStyle(.roundedBorder)}}
            }
            if !error.isEmpty{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
            Divider()
            actions
        }.padding(18).frame(width:700,height:560).interactiveDismissDisabled(busy).task{
            let repo=request.repo
            let result=await Task.detached(priority:.utility){Result{try CommitAIInput.load(repo)}}.value
            loading=false
            switch result{case .success(let value):draft=value;preview=value.preview(includePatch:includePatch,language:language,conventional:conventional)
            case .failure(let e):error=e.localizedDescription}
        }
    }
    private var header:some View{
        HStack(alignment:.top,spacing:10){
            Image(systemName:"sparkles").font(.system(size:26)).foregroundStyle(.tint)
            VStack(alignment:.leading,spacing:5){Text("Assistant de commit").font(.title2.weight(.semibold));Text(provider == .off ? "Activez un fournisseur dans Réglages → IA." : provider.title+" · "+model).font(.caption).foregroundStyle(.secondary)}
            Spacer()
            SettingsLink{Label("Réglages IA",systemImage:"gearshape")}.buttonStyle(.borderless)
        }
    }
    private func payload(_ draft:CommitAIInput)->some View {
        VStack(alignment:.leading,spacing:9){
            Toggle("Analyser le code modifié (diff indexé)",isOn:$includePatch).disabled(busy).onChange(of:includePatch){_,new in preview=draft.preview(includePatch:new,language:language,conventional:conventional);suggestion=""}
            Text("Le titre sera généré à partir de tes changements indexés ci-dessous, sans description à saisir. Tu peux expurger le code confidentiel ou désactiver son inclusion avant l’envoi.").font(.caption).foregroundStyle(.secondary)
            TextEditor(text:$preview).font(.system(.caption,design:.monospaced)).scrollContentBackground(.hidden).padding(7).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7)).disabled(busy)
            HStack{Text("Destination : "+(provider.endpoint.isEmpty ? "aucune":provider.endpoint)).font(.caption2).foregroundStyle(.secondary);Spacer();Text("\(preview.count) / 20 000 caractères").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}
        }
    }
    private var actions:some View{
        HStack{
            if busy{ProgressView().controlSize(.small)}
            Spacer()
            Button("Fermer"){dismiss()}.disabled(busy)
            Button("Générer via "+provider.title){generate()}.disabled(loading || busy || draft==nil || provider == .off || model.isEmpty || preview.isEmpty || preview.count>CommitAIInput.maxCharacters)
            Button("Utiliser le titre"){accept()}.buttonStyle(.borderedProminent).disabled(busy || suggestion.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }
    }
    private func generate(){
        let choice=provider,selectedModel=model,input=preview
        busy=true;error=""
        Task{
            do{suggestion=try await CommitAI.generate(provider:choice,model:selectedModel,input:input)}
            catch{self.error=error.localizedDescription}
            busy=false
        }
    }
    private func accept(){
        guard let draft else{return}
        let repo=request.repo,value=suggestion.trimmingCharacters(in:.whitespacesAndNewlines)
        busy=true
        Task{
            let current=await Task.detached(priority:.utility){(try? draft.stillCurrent(repo)) == true}.value
            busy=false
            if current{onAccept(value);dismiss()}else{error="L’index a changé. Fermez puis relancez l’assistant."}
        }
    }
}
