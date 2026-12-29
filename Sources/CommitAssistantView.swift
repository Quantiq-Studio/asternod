import SwiftUI

// Each hosted provider owns a separate, ephemeral key draft. Recreating this view
// when the provider changes prevents saving an OpenAI draft under Claude (or vice versa).
private struct HostedCommitAISettings:View {
    let provider:CommitAIProvider
    @Binding var model:String
    @State private var key=""
    @State private var saved=false
    @State private var notice=""
    private var name:String{provider.keyName ?? "API"}
    var body:some View {
        Group {
            TextField("Modèle "+name,text:$model).onAppear{refresh()}
            SecureField("Clé API "+name,text:$key)
            HStack{
                Text(saved ? "Clé dans le Trousseau":"Aucune clé enregistrée").foregroundStyle(.secondary)
                Spacer()
                Button("Enregistrer"){
                    do{try CommitAIKeychain.save(key,for:provider);key="";saved=true;notice="Clé enregistrée."}
                    catch{notice=error.localizedDescription}
                }.disabled(key.isEmpty)
                Button("Retirer"){
                    do{try CommitAIKeychain.remove(for:provider);saved=false;key="";notice="Clé retirée."}
                    catch{notice=error.localizedDescription}
                }.disabled(!saved)
            }
            if provider == .claude{
                Text("Haiku est sélectionné par défaut pour une génération rapide et économique ; saisissez un autre identifiant de modèle Claude si nécessaire.").font(.caption).foregroundStyle(.secondary)
                Link("Gérer mes clés API Claude",destination:URL(string:"https://platform.claude.com/settings/keys")!)
                Link("Consulter les modèles Claude",destination:URL(string:"https://platform.claude.com/docs/fr/models/overview")!)
                Text("La Console Claude et l’abonnement Claude sont distincts. L’API utilise les crédits ou la facturation de votre compte Anthropic. Aucun abonnement Asternod.").font(.caption).foregroundStyle(.secondary)
            }else{
                Link("Gérer mes clés API et ma facturation OpenAI",destination:URL(string:"https://platform.openai.com/api-keys")!)
                Text("L’API est facturée séparément de ChatGPT. Aucun abonnement Asternod.").font(.caption).foregroundStyle(.secondary)
            }
            if !notice.isEmpty{Text(notice).font(.caption).foregroundStyle(.secondary)}
        }
    }
    private func refresh(){saved=CommitAIKeychain.exists(for:provider)}
}
struct CommitAISettings:View {
    @AppStorage("commitAIProvider") private var provider:CommitAIProvider = .off
    @AppStorage("commitAIOpenAIModel") private var openAIModel="gpt-6.1-terra"
    @AppStorage("commitAIOllamaModel") private var ollamaModel=""
    @AppStorage("commitAIClaudeModel") private var claudeModel=CommitAIProvider.defaultClaudeModel
    @AppStorage("commitAILanguage") private var language="English"
    @AppStorage("commitAIConventional") private var conventional=true
    @AppStorage("commitAIDirective") private var directive=""
    var body:some View {
        Form{
            Section("Fournisseur"){
                Picker("Assistant de commit",selection:$provider){ForEach(CommitAIProvider.allCases){p in Text(p.title).tag(p)}}
                if provider == .openAI{
                    HostedCommitAISettings(provider:.openAI,model:$openAIModel).id(CommitAIProvider.openAI)
                }else if provider == .claude{
                    HostedCommitAISettings(provider:.claude,model:$claudeModel).id(CommitAIProvider.claude)
                }else if provider == .managedLocal{
                    ManagedLocalAIView()
                }else if provider == .ollama{
                    TextField("Nom du modèle installé",text:$ollamaModel,prompt:Text("ex. qwen3:8b"))
                    Text("Serveur 127.0.0.1:11434. Installez un modèle local et désactivez les fonctionnalités cloud d’Ollama si vous exigez un traitement entièrement local. Asternod ne télécharge aucun modèle.").font(.caption).foregroundStyle(.secondary)
                    Link("Configuration Ollama",destination:URL(string:"https://docs.ollama.com/faq")!)
                }
            }
            Section("Message de commit"){
                Picker("Langue",selection:$language){Text("Anglais").tag("English");Text("Français").tag("Français")}
                Toggle("Utiliser Conventional Commits",isOn:$conventional)
                namingGuidelines
                Text("L’assistant analyse le vrai diff des changements indexés pour proposer un titre et une description facultative. Aucune description à rédiger. Vous relisez les données transmises avant chaque requête ; aucun commit automatique.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    private var namingGuidelines:some View {
        VStack(alignment:.leading,spacing:8){
            HStack{
                Text("Consigne personnalisée").font(.subheadline.weight(.semibold))
                Spacer()
                Button("Effacer"){directive=""}.buttonStyle(.borderless).disabled(directive.isEmpty)
            }
            Text("Appliquée à chaque génération. Elle peut préciser ou remplacer les réglages de langue et de format.").font(.caption).foregroundStyle(.secondary)
            ZStack(alignment:.topLeading){
                TextEditor(text:$directive).font(.body).scrollContentBackground(.hidden).padding(5)
                    .frame(minHeight:90,maxHeight:120)
                    .onChange(of:directive){_,new in
                        if new.count>CommitAIInput.maxDirectiveCharacters{directive=String(new.prefix(CommitAIInput.maxDirectiveCharacters))}
                    }
                if directive.isEmpty{
                    Text("Ex. : Préfixer par feat/fix/docs. Utiliser l’anglais et un verbe à l’impératif. Ajouter un identifiant Jira uniquement s’il figure dans les éléments analysés.")
                        .font(.body).foregroundStyle(.tertiary).padding(10).allowsHitTesting(false)
                }
            }.background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
            HStack{
                Text("Facultative · enregistrée automatiquement").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(directive.count) / \(CommitAIInput.maxDirectiveCharacters)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
}
struct CommitAssistantRequest:Identifiable {let id=UUID();let repo:String}
struct CommitAssistantView:View {
    let request:CommitAssistantRequest
    let onAccept:(CommitMessage)->Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("commitAIProvider") private var provider:CommitAIProvider = .off
    @AppStorage("commitAIOpenAIModel") private var openAIModel="gpt-6.1-terra"
    @AppStorage("commitAIOllamaModel") private var ollamaModel=""
    @AppStorage("commitAIClaudeModel") private var claudeModel=CommitAIProvider.defaultClaudeModel
    @AppStorage("commitAILanguage") private var language="English"
    @AppStorage("commitAIConventional") private var conventional=true
    @AppStorage("commitAIDirective") private var directive=""
    @State private var draft:CommitAIInput?
    @State private var preview=""
    @State private var includePatch=CommitAIInput.defaultIncludePatch
    @State private var loading=true
    @State private var busy=false
    @State private var suggestion=""
    @State private var suggestionBody=""
    @State private var hasSuggestion=false
    @State private var error=""
    @State private var languageWarning=false
    @State private var showDirective=true
    @State private var generationTask:Task<Void,Never>?
    @StateObject private var managedSetup=ManagedLocalSetup.shared
    private var managedReady:Bool{managedSetup.enginePresent && managedSetup.filePresent && managedSetup.phase == .idle && !managedSetup.installingEngine}
    private var model:String{
        switch provider{case .managedLocal:return ManagedLocalModel.recommended.name;case .openAI:return openAIModel;case .claude:return claudeModel;case .ollama:return ollamaModel;case .off:return ""}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            header
            if loading{ProgressView("Lecture de l’index…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let draft{
                payload(draft)
                if hasSuggestion{
                    suggestedMessage
                    if languageWarning { Label("Le modèle n’a pas confirmé le français dans tout le message. Relancez ou corrigez la proposition.",systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                }
            }
            if provider == .managedLocal && !managedReady{
                Label("Installez le moteur et téléchargez le modèle dans Réglages → IA avant de générer un message.",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)
            }
            if !error.isEmpty{Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
            Divider()
            actions
        }.padding(18).frame(width:720,height:640).interactiveDismissDisabled(busy)
            .onAppear{if provider == .managedLocal{managedSetup.refresh()}}
            .onChange(of:provider){_,new in if new == .managedLocal{managedSetup.refresh()}}
            .task{
            let repo=request.repo
            let result=await Task.detached(priority:.utility){Result{try CommitAIInput.load(repo)}}.value
            loading=false
            switch result{case .success(let value):draft=value;preview=value.preview(includePatch:includePatch,language:language,conventional:conventional)
            case .failure(let e):error=e.localizedDescription}
        }
    }
    private var suggestedMessage:some View{
        VStack(alignment:.leading,spacing:6){
            Text("Message généré · modifiable").font(.caption.weight(.semibold))
            TextField("Titre du commit",text:$suggestion).textFieldStyle(.roundedBorder)
            Text("Description (facultative)").font(.caption).foregroundStyle(.secondary)
            TextEditor(text:$suggestionBody).font(.body).scrollContentBackground(.hidden).padding(5).frame(height:82).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7))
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
            Toggle("Analyser le code modifié (diff indexé)",isOn:$includePatch).disabled(busy).onChange(of:includePatch){_,new in preview=draft.preview(includePatch:new,language:language,conventional:conventional);suggestion="";suggestionBody="";hasSuggestion=false}
            Text("Le message sera généré à partir de tes changements indexés ci-dessous, sans description à saisir. Tu peux expurger le code confidentiel ou désactiver son inclusion avant la génération.").font(.caption).foregroundStyle(.secondary)
            if !CommitAIInput.directive(directive).isEmpty{
                DisclosureGroup("Consigne personnalisée appliquée",isExpanded:$showDirective){
                    ScrollView{
                        Text(CommitAIInput.directive(directive)).font(.caption).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(maxHeight:95)
                    Text("Incluse dans la requête ; modifiable dans Réglages → IA.").font(.caption2).foregroundStyle(.secondary)
                }.font(.caption).padding(7).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
            }
            TextEditor(text:$preview).font(.system(.caption,design:.monospaced)).scrollContentBackground(.hidden).padding(7).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7)).disabled(busy)
            HStack{Text("Destination : "+(provider == .managedLocal ? "Ce Mac · hors connexion" : (provider.endpoint.isEmpty ? "aucune":provider.endpoint))).font(.caption2).foregroundStyle(.secondary);Spacer();Text("\(preview.count) / 20 000 caractères").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}
        }
    }
    private var actions:some View{
        HStack{
            if busy{ProgressView().controlSize(.small);if provider == .managedLocal, generationTask != nil{Button("Annuler la génération"){generationTask?.cancel()}}}
            Spacer()
            Button("Fermer"){dismiss()}.disabled(busy)
            Button("Générer via "+provider.title){generate()}.disabled(loading || busy || draft==nil || provider == .off || (provider == .managedLocal && !managedReady) || model.isEmpty || preview.isEmpty || preview.count>CommitAIInput.maxCharacters)
            Button("Utiliser le message"){accept()}.buttonStyle(.borderedProminent).disabled(busy || !hasSuggestion || !CommitMessage(title:suggestion,body:suggestionBody).isValid)
        }
    }
    private func generate(){
        let choice=provider,selectedModel=model,input=preview,custom=CommitAIInput.directive(directive)
        busy=true;error="";hasSuggestion=false;languageWarning=false
        generationTask = Task{
            do{let message=try await CommitAI.generate(provider:choice,model:selectedModel,input:input,directive:custom);suggestion=message.title;suggestionBody=message.body;hasSuggestion=true;languageWarning=choice == .managedLocal && LocalCompletionConfiguration.outputLanguage(input:input,directive:custom) == .french && !LocalCompletionConfiguration.isLikelyFrench(message)}
            catch is CancellationError{self.error="Génération annulée."}
            catch{self.error=error.localizedDescription}
            generationTask=nil;busy=false
        }
    }
    private func accept(){
        guard let draft else{return}
        let repo=request.repo,value=CommitMessage(title:suggestion,body:suggestionBody)
        guard value.isValid else{return}
        busy=true
        Task{
            let current=await Task.detached(priority:.utility){(try? draft.stillCurrent(repo)) == true}.value
            busy=false
            if current{onAccept(value);dismiss()}else{error="L’index a changé. Fermez puis relancez l’assistant."}
        }
    }
}
