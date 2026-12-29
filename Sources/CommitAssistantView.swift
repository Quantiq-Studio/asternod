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
            TextField(L10n.text("Modèle ", "Model ")+name,text:$model).onAppear{refresh()}
            SecureField(L10n.text("Clé API ", "API key ")+name,text:$key)
            HStack{
                Text(saved ? L10n.text("Clé dans le Trousseau", "Key in Keychain"):L10n.text("Aucune clé enregistrée", "No saved key")).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Enregistrer", "Save")){
                    do{try CommitAIKeychain.save(key,for:provider);key="";saved=true;notice=L10n.text("Clé enregistrée.", "Key saved.")}
                    catch{notice=error.localizedDescription}
                }.disabled(key.isEmpty)
                Button(L10n.text("Retirer", "Remove")){
                    do{try CommitAIKeychain.remove(for:provider);saved=false;key="";notice=L10n.text("Clé retirée.", "Key removed.")}
                    catch{notice=error.localizedDescription}
                }.disabled(!saved)
            }
            if provider == .claude{
                Text(L10n.text("Haiku est sélectionné par défaut pour une génération rapide et économique ; saisissez un autre identifiant de modèle Claude si nécessaire.", "Haiku is selected by default for fast, economical generation. Enter another Claude model ID if needed.")).font(.caption).foregroundStyle(.secondary)
                Link(L10n.text("Gérer mes clés API Claude", "Manage Claude API keys"),destination:URL(string:"https://platform.claude.com/settings/keys")!)
                Link(L10n.text("Consulter les modèles Claude", "Browse Claude models"),destination:URL(string:"https://platform.claude.com/docs/fr/models/overview")!)
                Text(L10n.text("La Console Claude et l’abonnement Claude sont distincts. L’API utilise les crédits ou la facturation de votre compte Anthropic. Aucun abonnement Asternod.", "Claude Console and Claude subscriptions are separate. The API uses your Anthropic account credits or billing. No Asternod subscription.")).font(.caption).foregroundStyle(.secondary)
            }else{
                Link(L10n.text("Gérer mes clés API et ma facturation OpenAI", "Manage OpenAI API keys and billing"),destination:URL(string:"https://platform.openai.com/api-keys")!)
                Text(L10n.text("L’API est facturée séparément de ChatGPT. Aucun abonnement Asternod.", "API billing is separate from ChatGPT. No Asternod subscription.")).font(.caption).foregroundStyle(.secondary)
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
            Section(L10n.text("Fournisseur", "Provider")){
                Picker(L10n.text("Assistant de commit", "Commit assistant"),selection:$provider){ForEach(CommitAIProvider.allCases){p in Text(p.title).tag(p)}}
                if provider == .openAI{
                    HostedCommitAISettings(provider:.openAI,model:$openAIModel).id(CommitAIProvider.openAI)
                }else if provider == .claude{
                    HostedCommitAISettings(provider:.claude,model:$claudeModel).id(CommitAIProvider.claude)
                }else if provider == .managedLocal{
                    ManagedLocalAIView()
                }else if provider == .ollama{
                    TextField(L10n.text("Nom du modèle installé", "Installed model name"),text:$ollamaModel,prompt:Text("ex. qwen3:8b"))
                    Text(L10n.text("Serveur 127.0.0.1:11434. Installez un modèle local et désactivez les fonctionnalités cloud d’Ollama si vous exigez un traitement entièrement local. Asternod ne télécharge aucun modèle.", "Server 127.0.0.1:11434. Install a local model and disable Ollama cloud features if you require fully local processing. Asternod does not download models.")).font(.caption).foregroundStyle(.secondary)
                    Link(L10n.text("Configuration Ollama", "Ollama configuration"),destination:URL(string:"https://docs.ollama.com/faq")!)
                }
            }
            Section(L10n.text("Message de commit", "Commit message")){
                Picker(L10n.text("Langue", "Language"),selection:$language){Text(L10n.text("Anglais", "English")).tag("English");Text(L10n.text("Français", "French")).tag("Français")}
                Toggle(L10n.text("Utiliser Conventional Commits", "Use Conventional Commits"),isOn:$conventional)
                namingGuidelines
                Text(L10n.text("L’assistant analyse le vrai diff des changements indexés pour proposer un titre et une description facultative. Aucune description à rédiger. Vous relisez les données transmises avant chaque requête ; aucun commit automatique.", "The assistant analyzes the actual staged diff to suggest a title and optional description. No description required. Review the data before each request; no automatic commit.")).font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    private var namingGuidelines:some View {
        VStack(alignment:.leading,spacing:8){
            HStack{
                Text(L10n.text("Consigne personnalisée", "Custom instruction")).font(.subheadline.weight(.semibold))
                Spacer()
                Button(L10n.text("Effacer", "Clear")){directive=""}.buttonStyle(.borderless).disabled(directive.isEmpty)
            }
            Text(L10n.text("Appliquée à chaque génération. Elle peut préciser ou remplacer les réglages de langue et de format.", "Applied to each generation. It may refine or override language and format settings.")).font(.caption).foregroundStyle(.secondary)
            ZStack(alignment:.topLeading){
                TextEditor(text:$directive).font(.body).scrollContentBackground(.hidden).padding(5)
                    .frame(minHeight:90,maxHeight:120)
                    .onChange(of:directive){_,new in
                        if new.count>CommitAIInput.maxDirectiveCharacters{directive=String(new.prefix(CommitAIInput.maxDirectiveCharacters))}
                    }
                if directive.isEmpty{
                    Text(L10n.text("Ex. : Préfixer par feat/fix/docs. Utiliser l’anglais et un verbe à l’impératif. Ajouter un identifiant Jira uniquement s’il figure dans les éléments analysés.", "E.g., prefix with feat/fix/docs. Use English and an imperative verb. Add a Jira ID only if present in analyzed data."))
                        .font(.body).foregroundStyle(.tertiary).padding(10).allowsHitTesting(false)
                }
            }.background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
            HStack{
                Text(L10n.text("Facultative · enregistrée automatiquement", "Optional · saved automatically")).font(.caption).foregroundStyle(.secondary)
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
            if loading{ProgressView(L10n.text("Lecture de l’index…", "Reading index…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let draft{
                payload(draft)
                if hasSuggestion{
                    suggestedMessage
                    if languageWarning { Label(L10n.text("Le modèle n’a pas confirmé le français dans tout le message. Relancez ou corrigez la proposition.", "The model did not confirm French throughout the message. Regenerate or correct the suggestion."),systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                }
            }
            if provider == .managedLocal && !managedReady{
                Label(L10n.text("Installez le moteur et téléchargez le modèle dans Réglages → IA avant de générer un message.", "Install the engine and download the model in Settings → AI before generating a message."),systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)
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
            Text(L10n.text("Message généré · modifiable", "Generated message · editable")).font(.caption.weight(.semibold))
            TextField(L10n.text("Titre du commit", "Commit title"),text:$suggestion).textFieldStyle(.roundedBorder)
            Text(L10n.text("Description (facultative)", "Description (optional)")).font(.caption).foregroundStyle(.secondary)
            TextEditor(text:$suggestionBody).font(.body).scrollContentBackground(.hidden).padding(5).frame(height:82).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7))
        }
    }
    private var header:some View{
        HStack(alignment:.top,spacing:10){
            Image(systemName:"sparkles").font(.system(size:26)).foregroundStyle(.tint)
            VStack(alignment:.leading,spacing:5){Text(L10n.text("Assistant de commit", "Commit assistant")).font(.title2.weight(.semibold));Text(provider == .off ? L10n.text("Activez un fournisseur dans Réglages → IA.", "Enable a provider in Settings → AI.") : provider.title+" · "+model).font(.caption).foregroundStyle(.secondary)}
            Spacer()
            SettingsLink{Label(L10n.text("Réglages IA", "AI settings"),systemImage:"gearshape")}.buttonStyle(.borderless)
        }
    }
    private func payload(_ draft:CommitAIInput)->some View {
        VStack(alignment:.leading,spacing:9){
            Toggle(L10n.text("Analyser le code modifié (diff indexé)", "Analyze modified code (staged diff)"),isOn:$includePatch).disabled(busy).onChange(of:includePatch){_,new in preview=draft.preview(includePatch:new,language:language,conventional:conventional);suggestion="";suggestionBody="";hasSuggestion=false}
            Text(L10n.text("Le message sera généré à partir de tes changements indexés ci-dessous, sans description à saisir. Tu peux expurger le code confidentiel ou désactiver son inclusion avant la génération.", "The message will be generated from staged changes below, with no description required. Remove confidential code or exclude it before generation.")).font(.caption).foregroundStyle(.secondary)
            if !CommitAIInput.directive(directive).isEmpty{
                DisclosureGroup(L10n.text("Consigne personnalisée appliquée", "Custom instruction applied"),isExpanded:$showDirective){
                    ScrollView{
                        Text(CommitAIInput.directive(directive)).font(.caption).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(maxHeight:95)
                    Text(L10n.text("Incluse dans la requête ; modifiable dans Réglages → IA.", "Included in the request; editable in Settings → AI.")).font(.caption2).foregroundStyle(.secondary)
                }.font(.caption).padding(7).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
            }
            TextEditor(text:$preview).font(.system(.caption,design:.monospaced)).scrollContentBackground(.hidden).padding(7).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7)).disabled(busy)
            HStack{Text(L10n.text("Destination : ", "Destination: ")+(provider == .managedLocal ? L10n.text("Ce Mac · hors connexion", "This Mac · offline") : (provider.endpoint.isEmpty ? L10n.text("aucune", "none"):provider.endpoint))).font(.caption2).foregroundStyle(.secondary);Spacer();Text(L10n.text("\(preview.count) / 20 000 caractères", "\(preview.count) / 20,000 characters")).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}
        }
    }
    private var actions:some View{
        HStack{
            if busy{ProgressView().controlSize(.small);if provider == .managedLocal, generationTask != nil{Button(L10n.text("Annuler la génération", "Cancel generation")){generationTask?.cancel()}}}
            Spacer()
            Button(L10n.text("Fermer", "Close")){dismiss()}.disabled(busy)
            Button(L10n.text("Générer via ", "Generate using ")+provider.title){generate()}.disabled(loading || busy || draft==nil || provider == .off || (provider == .managedLocal && !managedReady) || model.isEmpty || preview.isEmpty || preview.count>CommitAIInput.maxCharacters)
            Button(L10n.text("Utiliser le message", "Use message")){accept()}.buttonStyle(.borderedProminent).disabled(busy || !hasSuggestion || !CommitMessage(title:suggestion,body:suggestionBody).isValid)
        }
    }
    private func generate(){
        let choice=provider,selectedModel=model,input=preview,custom=CommitAIInput.directive(directive)
        busy=true;error="";hasSuggestion=false;languageWarning=false
        generationTask = Task{
            do{let message=try await CommitAI.generate(provider:choice,model:selectedModel,input:input,directive:custom);suggestion=message.title;suggestionBody=message.body;hasSuggestion=true;languageWarning=choice == .managedLocal && LocalCompletionConfiguration.outputLanguage(input:input,directive:custom) == .french && !LocalCompletionConfiguration.isLikelyFrench(message)}
            catch is CancellationError{self.error=L10n.text("Génération annulée.", "Generation cancelled.")}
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
            if current{onAccept(value);dismiss()}else{error=L10n.text("L’index a changé. Fermez puis relancez l’assistant.", "The index changed. Close and reopen the assistant.")}
        }
    }
}
