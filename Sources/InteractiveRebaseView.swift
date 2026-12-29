import SwiftUI

struct InteractiveRebaseView:View {
    let repo:String
    let snapshot:GitSnapshot
    let initialBase:String?
    let onStart:(InteractiveRebasePlan)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedBase:String
    @State private var manualBase=""
    @State private var plan:InteractiveRebasePlan?
    @State private var error=""
    @State private var loading=false
    @State private var token=UUID()

    private struct BaseChoice:Identifiable {
        let ref:String
        let title:String
        var id:String{ref}
    }
    init(repo:String,snapshot:GitSnapshot,initialBase:String?=nil,onStart:@escaping(InteractiveRebasePlan)->Void){
        self.repo=repo;self.snapshot=snapshot;self.initialBase=initialBase;self.onStart=onStart
        let base=(try? initialBase.map{try GitInteractiveRebase.canonicalRef($0,snapshot:snapshot)}) ?? nil
        let upstream=(try? GitInteractiveRebase.canonicalRef(snapshot.upstream,snapshot:snapshot))
        let candidate=snapshot.branches.first{!$0.remote && $0.name != snapshot.branch && ($0.name=="main" || $0.name=="master")}
        let other=snapshot.branches.first{!$0.remote && $0.name != snapshot.branch}
        _selectedBase=State(initialValue:base ?? upstream ?? candidate.map{"refs/heads/"+$0.name} ?? other.map{"refs/heads/"+$0.name} ?? "")
    }
    private var choices:[BaseChoice]{
        var output=snapshot.branches.filter{$0.remote || $0.name != snapshot.branch}.map{b in
            BaseChoice(ref:(b.remote ? "refs/remotes/":"refs/heads/")+b.name,title:(b.remote ? "Distante · ":"Locale · ")+b.name)
        }
        if GitSafety.isOID(selectedBase){output.insert(BaseChoice(ref:selectedBase,title:"Commit · "+String(selectedBase.prefix(12))),at:0)}
        if !selectedBase.isEmpty,!output.contains(where:{$0.ref==selectedBase}) {
            output.insert(BaseChoice(ref:selectedBase,title:selectedBase),at:0)
        }
        return output
    }
    private var titleBar:some View{
        HStack(alignment:.top,spacing:12){
            ZStack{
                RoundedRectangle(cornerRadius:12).fill(Color.accentColor.opacity(0.13)).frame(width:45,height:45)
                Image(systemName:"arrow.triangle.branch").font(.title2.weight(.semibold)).foregroundStyle(Color.accentColor)
            }
            VStack(alignment:.leading,spacing:4){
                Text("Rebase interactif").font(.title2.weight(.semibold))
                Text("Réorganisez les commits locaux avant de les rejouer sur une base précise.").font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing:6){
                    Label(snapshot.branch,systemImage:"arrow.triangle.branch").font(.caption.monospaced())
                    Text(String(snapshot.head.prefix(8))).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Fermer"){dismiss()}.keyboardShortcut(.cancelAction)
        }
        .padding(18)
    }
    private var baseBar:some View{
        VStack(alignment:.leading,spacing:8){
            HStack(spacing:10){
                Text("Nouvelle base").font(.subheadline.weight(.semibold))
                Picker("Base",selection:$selectedBase){
                    Text("Choisir une branche ou un commit…").tag("")
                    ForEach(choices){choice in Text(choice.title).tag(choice.ref)}
                }.labelsHidden().frame(minWidth:215)
                Button{reload()}label:{Label("Charger",systemImage:"arrow.clockwise")}
                    .disabled(selectedBase.isEmpty || loading)
                Spacer()
                if loading{ProgressView().controlSize(.small)}
            }
            HStack(spacing:8){
                TextField("Ou SHA complet d’un commit",text:$manualBase).textFieldStyle(.roundedBorder).font(.caption.monospaced())
                Button("Utiliser ce commit"){
                    selectedBase=manualBase.trimmingCharacters(in:.whitespacesAndNewlines)
                }.disabled(!GitSafety.isOID(manualBase.trimmingCharacters(in:.whitespacesAndNewlines)))
            }
            Text("Seuls les commits de la branche actuelle absents de la base seront proposés. Une plage contenant des merges est refusée.")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal,18).padding(.bottom,12)
    }
    private func actionColor(_ action:InteractiveRebaseAction)->Color{
        switch action{case .pick:return .secondary;case .squash:return .blue;case .fixup:return .indigo;case .drop:return .orange}
    }
    private func changeAction(_ entry:InteractiveRebaseEntry,action:InteractiveRebaseAction){
        guard let i=plan?.entries.firstIndex(where:{$0.id==entry.id}) else{return}
        plan?.entries[i].action=action
    }
    private func move(_ entry:InteractiveRebaseEntry,delta:Int){
        guard let i=plan?.entries.firstIndex(where:{$0.id==entry.id}),let count=plan?.entries.count,
              count>0,(0..<count).contains(i+delta) else{return}
        withAnimation(.easeInOut(duration:0.14)){plan?.entries.swapAt(i,i+delta)}
    }
    private func moveDrop(_ item:String,to target:InteractiveRebaseEntry)->Bool{
        guard let i=plan?.entries.firstIndex(where:{$0.id==item}),
              let targetIndex=plan?.entries.firstIndex(where:{$0.id==target.id}),i != targetIndex,
              let removed=plan?.entries.remove(at:i) else{return false}
        let index=min(targetIndex,plan?.entries.count ?? 0)
        withAnimation(.easeInOut(duration:0.14)){plan?.entries.insert(removed,at:index)}
        return true
    }
    private func commitRow(_ entry:InteractiveRebaseEntry,index:Int,count:Int)->some View {
        VStack(alignment:.leading,spacing:7){
            HStack(spacing:11){
                Image(systemName:"line.3.horizontal").foregroundStyle(.secondary).font(.caption)
                    .help("Glissez-déposez pour réordonner").draggable(entry.id)
                ZStack{
                    Circle().fill(actionColor(entry.action).opacity(0.12)).frame(width:28,height:28)
                    Text(String(index+1)).font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(actionColor(entry.action))
                }
                VStack(alignment:.leading,spacing:4){
                    Text(entry.subject).font(.subheadline.weight(.medium)).lineLimit(2)
                        .strikethrough(entry.action == .drop)
                        .foregroundStyle(entry.action == .drop ? Color.secondary:Color.primary)
                    Text(entry.short).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Picker("Action",selection:Binding(get:{plan?.entries.first(where:{$0.id==entry.id})?.action ?? entry.action},set:{changeAction(entry,action:$0)})){
                    ForEach(InteractiveRebaseAction.allCases){value in Text(value.title).tag(value)}
                }.labelsHidden().frame(width:176).help(entry.action.explanation)
                VStack(spacing:2){
                    Button{move(entry,delta:-1)}label:{Image(systemName:"chevron.up").font(.caption)}.disabled(index==0)
                        .help("Monter ce commit")
                    Button{move(entry,delta:1)}label:{Image(systemName:"chevron.down").font(.caption)}.disabled(index==count-1)
                        .help("Descendre ce commit")
                }.buttonStyle(.borderless)
            }
            if entry.action != .pick {
                Text(entry.action.explanation).font(.caption2).foregroundStyle(actionColor(entry.action)).padding(.leading,50)
            }
        }.padding(.vertical,8).padding(.horizontal,10)
            .background(Color.primary.opacity(index.isMultiple(of:2) ? 0.035:0.015),in:RoundedRectangle(cornerRadius:8))
            .dropDestination(for:String.self){items,_ in
                guard items.count==1,let item=items.first else{return false}
                return moveDrop(item,to:entry)
            }
    }
    private func summary(_ plan:InteractiveRebasePlan)->some View {
        VStack(alignment:.leading,spacing:7){
            HStack{
                Label("\(plan.entries.count) commits à rejouer",systemImage:"list.number").font(.subheadline.weight(.semibold))
                Spacer()
                Text("Base : "+String(plan.baseOID.prefix(8))).font(.caption.monospaced()).foregroundStyle(.secondary)
                Button("Réinitialiser"){reset()}.font(.caption)
            }
            HStack(spacing:10){
                Label("\(plan.resultCount) conservé(s)",systemImage:"checkmark.circle").foregroundStyle(.secondary)
                Label("\(plan.combinedCount) fusionné(s)",systemImage:"link").foregroundStyle(.blue)
                Label("\(plan.removedCount) retiré(s)",systemImage:"minus.circle").foregroundStyle(plan.removedCount>0 ? Color.orange:Color.secondary)
                if plan.isReordered{Label("Ordre modifié",systemImage:"arrow.up.arrow.down").foregroundStyle(.secondary)}
            }.font(.caption)
        }.padding(.horizontal,18).padding(.vertical,9)
    }
    private func commits(_ plan:InteractiveRebasePlan)->some View{
        ScrollView{
            LazyVStack(alignment:.leading,spacing:4){
                ForEach(Array(plan.entries.enumerated()),id:\.element.id){i,entry in
                    commitRow(entry,index:i,count:plan.entries.count)
                }
            }.padding(.horizontal,18).padding(.vertical,6)
        }.frame(minHeight:210,maxHeight:.infinity)
    }
    private var safetyBar:some View{
        VStack(alignment:.leading,spacing:7){
            Label("Une branche de secours asternod-backup/... sera créée avant toute réécriture.",systemImage:"shield.checkered")
                .font(.caption.weight(.medium))
            Text("Les identifiants changent. Si des commits sont déjà publiés, coordonnez la mise à jour de la branche distante. Aucun push automatique.")
                .font(.caption).foregroundStyle(.secondary)
            Text("En cas de conflit, Asternod ouvre un rebase en pause : vous pourrez résoudre les conflits, continuer ou annuler.")
                .font(.caption).foregroundStyle(.secondary)
            if let error=plan?.validationError{
                Label(error,systemImage:"exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(10)
            .background(Color.orange.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
            .padding(.horizontal,18).padding(.vertical,8)
    }
    private var footer:some View{
        HStack{
            Text("De haut en bas : ordre de rejeu. Glissez ou utilisez les flèches.").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Annuler"){dismiss()}
            Button("Vérifier et démarrer…"){
                guard let plan,plan.validationError==nil else{return}
                onStart(plan)
                dismiss()
            }.buttonStyle(.borderedProminent).disabled(loading || plan==nil || plan?.validationError != nil)
        }.padding(16)
    }
    var body:some View{
        VStack(spacing:0){
            titleBar
            baseBar
            Divider()
            if let plan,!loading {
                summary(plan)
                commits(plan)
            }else if loading{
                ProgressView("Lecture de la plage de commits…").frame(maxWidth:.infinity,maxHeight:.infinity)
            }else{
                ContentUnavailableView(error.isEmpty ? "Choisir une base":"Plan indisponible",systemImage:error.isEmpty ? "point.topleft.down.to.point.bottomright.curvepath":"exclamationmark.triangle",description:Text(error.isEmpty ? "Sélectionnez une branche ou ouvrez le plan depuis un commit plus ancien dans le graphe.":error))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Divider()
            safetyBar
            footer
        }.frame(width:760,height:625)
            .onAppear{if !selectedBase.isEmpty{reload()}}
            .onChange(of:selectedBase){_,_ in reload()}
            .onDisappear{token=UUID()}
    }
    private func reload(){
        guard !selectedBase.isEmpty else{plan=nil;error="";loading=false;token=UUID();return}
        let current=UUID();token=current;plan=nil;error="";loading=true
        let base=selectedBase,repository=repo
        Task{
            let result=await Task.detached(priority:.userInitiated){Result{try GitInteractiveRebase.load(repository,base:base)}}.value
            guard token==current else{return}
            loading=false
            switch result{case .success(let value):plan=value;case .failure(let failure):error=failure.localizedDescription}
        }
    }
    private func reset(){
        guard var current=plan else{return}
        let entries=Dictionary(uniqueKeysWithValues:current.entries.map{($0.id,$0)})
        current.entries=current.originalIDs.compactMap{entries[$0]}.map{entry in
            var restored=entry;restored.action = .pick;return restored
        }
        plan=current
    }
}
