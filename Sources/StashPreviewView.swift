import SwiftUI
import AppKit

struct StashPreviewRequest:Identifiable {
    let id=UUID()
    let repo:String
    let stash:GitStash
}

struct StashPreviewView:View {
    let request:StashPreviewRequest
    let canApply:Bool
    let onApply:(GitStash,Bool)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var preview:StashPreviewResult?
    @State private var selected:StashPreviewFile.ID?
    @State private var scope:StashScope?
    @State private var search=""
    @State private var loading=true
    @State private var error=""
    @State private var patch:StashPatch?
    @State private var displayedPatchID:StashPreviewFile.ID?
    @State private var patchLoading=false
    @State private var patchError=""
    private var selection:StashPreviewFile?{preview?.files.first{$0.id==selected}}
    private var visibleFiles:[StashPreviewFile]{
        guard let preview else{return []}
        let query=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return preview.files.filter{entry in
            (scope==nil || entry.scope==scope) && (query.isEmpty || entry.file.path.localizedCaseInsensitiveContains(query) || entry.file.oldPath?.localizedCaseInsensitiveContains(query)==true)
        }
    }
    var body:some View {
        VStack(spacing:0){
            heading
            Divider()
            if loading{
                ProgressView(L10n.text("Lecture du stash…", "Reading stash…")).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if !error.isEmpty{
                ContentUnavailableView(L10n.text("Stash indisponible", "Stash unavailable"),systemImage:"exclamationmark.triangle",description:Text(error)).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if let preview{
                summary(preview)
                Divider()
                HSplitView{
                    fileBrowser(preview).frame(minWidth:275,idealWidth:320,maxWidth:395)
                    inspector.frame(minWidth:445,maxWidth:.infinity,maxHeight:.infinity)
                }
            }
            Divider()
            footer
        }
        .frame(minWidth:860,minHeight:605)
        .task(id:request.id){await load()}
        .task(id:selected){await loadPatch()}
        .onChange(of:scope){_,_ in updateSelection()}
        .onChange(of:search){_,_ in updateSelection()}
        .onExitCommand{dismiss()}
    }

    private var heading:some View{
        HStack(alignment:.top,spacing:13){
            Image(systemName:"tray.full").font(.system(size:24,weight:.medium)).foregroundStyle(.tint)
                .frame(width:47,height:47).background(Color.accentColor.opacity(0.10),in:RoundedRectangle(cornerRadius:12))
            VStack(alignment:.leading,spacing:4){
                Text(L10n.text("Aperçu du stash", "Stash preview")).font(.title2.weight(.semibold))
                Text(request.stash.message).font(.subheadline).lineLimit(2).textSelection(.enabled)
                HStack(spacing:6){
                    Text(URL(fileURLWithPath:request.repo).lastPathComponent)
                    Text("·")
                    Text(request.stash.ref).font(.caption.monospaced())
                    Text("·")
                    Button{copy(request.stash.oid)}label:{Label(String(request.stash.oid.prefix(10)),systemImage:"doc.on.doc").font(.caption.monospaced())}
                        .buttonStyle(.borderless).help(L10n.text("Copier l’identifiant immuable du stash", "Copy immutable stash ID"))
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button{dismiss()}label:{Image(systemName:"xmark.circle.fill").font(.title3).foregroundStyle(.secondary)}
                .buttonStyle(.borderless).iconHelp(L10n.text("Fermer l’aperçu du stash", "Close stash preview"))
        }.padding(17)
    }
    private func color(_ scope:StashScope)->Color{
        switch scope{
        case .staged:return .green
        case .unstaged:return .orange
        case .untracked:return .teal
        }
    }
    private func summary(_ result:StashPreviewResult)->some View {
        HStack(spacing:9){
            Button{scope=nil}label:{
                HStack(spacing:7){Image(systemName:"doc.on.doc");Text(L10n.text("Tous", "All"));Text("\(result.files.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
                    .font(.subheadline.weight(.medium)).padding(.horizontal,9).padding(.vertical,7)
                    .background(scope==nil ? Color.accentColor.opacity(0.17):Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
            }.buttonStyle(.plain)
            ForEach(StashScope.allCases){kind in
                let count=result.sections.first{$0.scope==kind}?.files.count ?? 0
                Button{scope=scope==kind ? nil:kind}label:{
                    HStack(spacing:6){Image(systemName:kind.symbol).foregroundStyle(color(kind));Text(kind.title);Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
                        .font(.subheadline.weight(.medium)).padding(.horizontal,9).padding(.vertical,7)
                        .background(scope==kind ? color(kind).opacity(0.17):Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).help(kind.explanation)
            }
            Spacer(minLength:4)
            VStack(alignment:.trailing,spacing:3){
                Text(L10n.text("\(result.uniqueFileCount) chemin(s) enregistré(s)", "\(result.uniqueFileCount) saved path(s)")).font(.caption.weight(.medium))
                Text("Base \(String(result.base.prefix(8)))").font(.caption2.monospaced()).foregroundStyle(.secondary)
            }.help(L10n.text("Un fichier peut apparaître dans plusieurs états. Les compteurs décrivent les changements enregistrés.", "A file may appear in multiple states. Counts describe saved changes."))
        }.padding(.horizontal,16).padding(.vertical,10).background(.bar)
    }
    private func fileBrowser(_ result:StashPreviewResult)->some View{
        VStack(spacing:0){
            HStack(spacing:8){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(L10n.text("Filtrer les fichiers…", "Filter files…"),text:$search).textFieldStyle(.plain).font(.subheadline)
                if !search.isEmpty{Button{search=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Effacer le filtre des fichiers", "Clear file filter"))}
            }.padding(9).background(Color.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:7)).padding(10)
            Divider()
            if visibleFiles.isEmpty{
                ContentUnavailableView(search.isEmpty ? L10n.text("Aucune modification dans cet état", "No changes in this state"):L10n.text("Aucun fichier trouvé", "No files found"),systemImage:search.isEmpty ? "checkmark.circle":"magnifyingglass")
                    .frame(maxHeight:.infinity)
            }else{
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:10){
                        ForEach(StashScope.allCases){kind in
                            let group=visibleFiles.filter{$0.scope==kind}
                            if !group.isEmpty{
                                VStack(alignment:.leading,spacing:4){
                                    HStack(spacing:6){
                                        Image(systemName:kind.symbol)
                                        Text(kind.title.uppercased()).tracking(0.6)
                                        Spacer()
                                        Text("\(group.count)").monospacedDigit()
                                    }.font(.caption2.weight(.semibold)).foregroundStyle(color(kind)).padding(.horizontal,10).padding(.top,5)
                                    ForEach(group){entry in
                                        Button{selected=entry.id}label:{ReviewFileRow(file:entry.file,selected:selected==entry.id)}
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("\(entry.scope.title), \(entry.file.path), \(entry.file.kind.title)")
                                    }
                                }
                            }
                        }
                    }.padding(7)
                }
            }
            Divider()
            HStack{Text("\(visibleFiles.count) / \(result.files.count) modifications").font(.caption.monospacedDigit()).foregroundStyle(.secondary);Spacer()}
                .padding(10)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background(Color.primary.opacity(0.018))
    }

    private var inspector:some View{
        VStack(alignment:.leading,spacing:0){
            if let selection{
                let file=selection.file
                HStack(alignment:.top,spacing:10){
                    FileKindIcon(kind:file.kind,size:35)
                    VStack(alignment:.leading,spacing:4){
                        Text(file.path).font(.subheadline.weight(.semibold)).lineLimit(2).textSelection(.enabled)
                        if let old=file.oldPath{Text(L10n.text("Avant : \(old)", "Before: \(old)")).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)}
                        HStack(spacing:7){
                            Label(selection.scope.title,systemImage:selection.scope.symbol).foregroundStyle(color(selection.scope))
                            Text("· \(file.kind.title)").foregroundStyle(.secondary)
                            LineDelta(adds:file.additions,deletes:file.deletions,binary:file.binary)
                        }.font(.caption)
                        Text(selection.scope.explanation).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    Spacer()
                    if displayedPatchID==selection.id,let patch,!patch.text.isEmpty,patch.unavailableReason==nil{
                        Button{copy(patch.text)}label:{Label(patch.truncated ? L10n.text("Copier l’extrait", "Copy excerpt"):L10n.text("Copier le diff", "Copy diff"),systemImage:"doc.on.doc")}.buttonStyle(.borderless).font(.caption)
                    }
                }.padding(13).background(.bar)
                Divider()
                if patchLoading || displayedPatchID != selection.id{ProgressView(L10n.text("Lecture du diff…", "Reading diff…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if !patchError.isEmpty{
                    ContentUnavailableView(L10n.text("Diff indisponible", "Diff unavailable"),systemImage:"exclamationmark.triangle",description:Text(patchError)).frame(maxWidth:.infinity,maxHeight:.infinity)
                }else if let patch{
                    if let reason=patch.unavailableReason{
                        ContentUnavailableView(L10n.text("Aperçu limité", "Limited preview"),systemImage:"doc.text.magnifyingglass",description:Text(reason)).frame(maxWidth:.infinity,maxHeight:.infinity)
                    }else if patch.text.isEmpty{
                        ContentUnavailableView(L10n.text("Aucun diff textuel", "No text diff"),systemImage:"doc.text").frame(maxWidth:.infinity,maxHeight:.infinity)
                    }else{
                        if patch.truncated{
                            Label(L10n.text("Extrait limité à \(GitStashPreview.displayLimit.formatted()) caractères. Les statistiques concernent le fichier complet.", "Excerpt limited to \(GitStashPreview.displayLimit.formatted()) characters. Statistics cover the entire file."),systemImage:"info.circle")
                                .font(.caption).foregroundStyle(.secondary).padding(10).frame(maxWidth:.infinity,alignment:.leading).background(Color.orange.opacity(0.08))
                        }
                        DiffDisplay(diff:patch.text,kind:file.kind)
                    }
                }else{ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)}
            }else{
                ContentUnavailableView(L10n.text("Examiner un fichier", "Inspect a file"),systemImage:"doc.text.magnifyingglass",description:Text(L10n.text("Sélectionnez un fichier d’un état pour consulter exactement ce qui a été mis de côté.", "Select a file from a state to inspect exactly what was stashed."))).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }

    private var footer:some View{
        HStack(alignment:.center,spacing:10){
            VStack(alignment:.leading,spacing:4){
                Label(L10n.text("Lecture seule", "Read-only"),systemImage:"lock.shield").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(L10n.text("L’index affiché est celui enregistré ; l’application standard ne rétablit pas forcément l’indexation d’origine.", "The displayed index is the saved index; standard apply may not restore original staging.")).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if !canApply{Text(L10n.text("Appliquez le stash depuis un dépôt propre, sans autre opération en cours.", "Apply the stash from a clean repository with no operation in progress.")).font(.caption2).foregroundStyle(.orange)}
            }
            Spacer(minLength:15)
            Button(L10n.text("Fermer", "Close")){dismiss()}.keyboardShortcut(.cancelAction)
            Button(L10n.text("Appliquer", "Apply")){finish(pop:false)}.disabled(!canApply || preview==nil || loading)
                .help(L10n.text("Restaure le contenu en conservant le stash.", "Restore content while retaining the stash."))
            Button(L10n.text("Appliquer et retirer…", "Apply and drop…")){finish(pop:true)}.buttonStyle(.borderedProminent).disabled(!canApply || preview==nil || loading)
                .help(L10n.text("Le stash n’est retiré qu’après son application réussie et après confirmation.", "The stash is dropped only after successful application and confirmation."))
        }.padding(13)
    }
    private func finish(pop:Bool){
        guard canApply,!loading,preview != nil else{return}
        onApply(request.stash,pop)
        dismiss()
    }
    private func copy(_ text:String){
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text,forType:.string)
    }
    private func updateSelection(){
        if !visibleFiles.contains(where:{$0.id==selected}){selected=visibleFiles.first?.id}
    }
    private func load()async{
        loading=true;error=""
        let repo=request.repo,stash=request.stash
        let result=await Task.detached(priority:.utility){Result{try GitStashPreview.load(repo,stash:stash)}}.value
        if Task.isCancelled{return}
        loading=false
        switch result{
        case .success(let value):preview=value;selected=value.files.first?.id
        case .failure(let failure):preview=nil;selected=nil;error=failure.localizedDescription
        }
    }
    private func loadPatch()async{
        patch=nil;displayedPatchID=nil;patchError="";patchLoading=false
        guard let preview,let selection else{return}
        patchLoading=true
        let result=await Task.detached(priority:.utility){Result{try GitStashPreview.patch(preview,file:selection)}}.value
        guard !Task.isCancelled,selected==selection.id else{return}
        displayedPatchID=selection.id;patchLoading=false
        switch result{case .success(let p):patch=p;case .failure(let failure):patchError=failure.localizedDescription}
    }
}
