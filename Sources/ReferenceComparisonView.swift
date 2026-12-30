import SwiftUI
import AppKit

private struct ReferenceInputField:View {
    let title:String
    @Binding var value:String
    let refs:[ComparisonRef]
    @State private var pickerOpen=false
    @State private var query=""
    private var filtered:[ComparisonRef] {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return refs.filter{q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || $0.revision.localizedCaseInsensitiveContains(q) || $0.kind.title.localizedCaseInsensitiveContains(q)}
    }
    private func icon(_ kind:ComparisonRefKind)->String {
        switch kind {
        case .head:return "location.fill"
        case .local:return "arrow.triangle.branch"
        case .remote:return "cloud"
        case .tag:return "tag"
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing:8) {
                Image(systemName:"arrow.triangle.branch").foregroundStyle(.secondary)
                TextField(L10n.text("Branche, tag ou SHA…", "Branch, tag or SHA…"),text:$value).textFieldStyle(.plain)
                    .font(.system(.body,design:.monospaced))
                    .accessibilityLabel(title)
                Button{query="";pickerOpen=true}label:{
                    Image(systemName:"chevron.down").font(.caption.weight(.semibold))
                }.buttonStyle(.borderless).iconHelp(L10n.text("Choisir une référence : ", "Choose reference: ")+title)
                    .popover(isPresented:$pickerOpen,arrowEdge:.bottom){selector}
            }.padding(9).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Color.primary.opacity(0.08)))
            Text(L10n.text("Sélection ou SHA d’un commit", "Selection or commit SHA")).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var selector:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:7){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(L10n.text("Rechercher une référence", "Search references"),text:$query).textFieldStyle(.plain)
            }.padding(8).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:7))
            if filtered.isEmpty {
                ContentUnavailableView.search(text:query).frame(height:130)
            }else{
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:4){
                        ForEach(ComparisonRefKind.allCases,id:\.self){kind in
                            let entries=filtered.filter{$0.kind==kind}
                            if !entries.isEmpty{
                                Text(kind.title.uppercased()).font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary).padding(.top,6).padding(.horizontal,7)
                                ForEach(entries){entry in
                                    Button{
                                        value=entry.revision;pickerOpen=false
                                    }label:{
                                        HStack(spacing:7){
                                            Image(systemName:icon(kind)).foregroundStyle(.secondary).frame(width:14)
                                            Text(entry.name).font(.system(.body,design:.monospaced)).lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer(minLength:4)
                                            if value==entry.revision || value==entry.name{Image(systemName:"checkmark").foregroundStyle(.tint)}
                                        }.padding(7).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                    }.buttonStyle(.plain).help(entry.revision)
                                }
                            }
                        }
                    }
                }.frame(maxHeight:300)
            }
        }.padding(12).frame(width:335)
    }
}

private struct ComparisonPatch:Sendable {
    let text:String
    let truncated:Bool
    init(_ raw:String){
        truncated=raw.count>160_000
        text=truncated ? String(raw.prefix(160_000)) : raw
    }
}
struct ReferenceComparisonView:View {
    let repo:String
    @Environment(\.dismiss) private var dismiss
    @State private var leftInput:String
    @State private var rightInput:String
    @State private var refs:[ComparisonRef]=[]
    @State private var comparison:ReferenceComparisonResult?
    @State private var selectedFile:ReviewFile?
    @State private var patch:ComparisonPatch?
    @State private var fileFilter=""
    @State private var kindFilter:ChangeKind?
    @State private var loadingRefs=false
    @State private var comparing=false
    @State private var loadingPatch=false
    @State private var errorText=""
    @State private var patchError=""
    @State private var refsError=""
    @State private var compareToken=UUID()
    @State private var patchToken=UUID()
    @State private var copied=false

    init(repo:String,initialLeft:String?=nil,initialRight:String?=nil){
        self.repo=repo
        _leftInput=State(initialValue:initialLeft ?? "HEAD")
        _rightInput=State(initialValue:initialRight ?? "")
    }
    private var canCompare:Bool {
        !comparing && !leftInput.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
            !rightInput.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }
    private var dirtySelection:Bool {
        guard let comparison else{return false}
        return leftInput.trimmingCharacters(in:.whitespacesAndNewlines) != comparison.left.input.trimmingCharacters(in:.whitespacesAndNewlines)
            || rightInput.trimmingCharacters(in:.whitespacesAndNewlines) != comparison.right.input.trimmingCharacters(in:.whitespacesAndNewlines)
    }
    var body:some View {
        VStack(spacing:0){
            header
            Divider()
            controls
            Divider()
            if comparing {
                ProgressView(L10n.text("Comparaison des commits…", "Comparing commits…")).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if !errorText.isEmpty {
                ContentUnavailableView(L10n.text("Comparaison impossible", "Comparison failed"),systemImage:"exclamationmark.triangle",description:Text(errorText))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if let result=comparison {
                resultContent(result)
            }else {
                ContentUnavailableView(L10n.text("Choisis deux références", "Choose two references"),systemImage:"arrow.left.arrow.right",description:Text(L10n.text("Branches, tags et SHA de commits peuvent être comparés, sans changer de branche ni modifier les fichiers.", "Compare branches, tags and commit SHAs without switching branches or changing files.")))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Divider()
            footer
        }.frame(minWidth:890,idealWidth:1080,minHeight:620,idealHeight:720)
            .task{
                await loadRefs()
                if canCompare && comparison==nil{beginComparison()}
            }
    }
    private var header:some View {
        HStack(spacing:12){
            Image(systemName:"arrow.left.arrow.right.square").font(.system(size:24,weight:.medium))
                .foregroundStyle(.tint).frame(width:45,height:45)
                .background(Color.accentColor.opacity(0.10),in:RoundedRectangle(cornerRadius:11))
            VStack(alignment:.leading,spacing:4){
                Text(L10n.text("Comparer deux références", "Compare two references")).font(.title2.weight(.semibold))
                Text(URL(fileURLWithPath:repo).lastPathComponent+" · Lecture seule").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(L10n.text("Fermer", "Close")){dismiss()}.keyboardShortcut(.cancelAction)
        }.padding(16)
    }
    private var controls:some View {
        VStack(alignment:.leading,spacing:10){
            HStack(alignment:.center,spacing:12){
                ReferenceInputField(title:"DE · base",value:$leftInput,refs:refs)
                Button(action:swap){
                    Image(systemName:"arrow.left.arrow.right").font(.system(size:16,weight:.medium))
                        .frame(width:29,height:29)
                }.buttonStyle(.bordered).help(L10n.text("Inverser le sens de comparaison", "Reverse comparison direction")).accessibilityLabel(L10n.text("Inverser les références", "Swap references"))
                ReferenceInputField(title:"VERS · cible",value:$rightInput,refs:refs)
                Button(L10n.text("Comparer", "Compare")){beginComparison()}.buttonStyle(.borderedProminent)
                    .controlSize(.large).disabled(!canCompare)
            }.disabled(comparing)
            HStack(spacing:8){
                Image(systemName:"info.circle").foregroundStyle(.secondary)
                Text(L10n.text("Les ajouts et suppressions sont lus de gauche vers droite. Les références distantes représentent les dernières références disponibles localement.", "Additions and deletions are read from left to right. Remote references are the latest locally available references."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:8)
                if loadingRefs{ProgressView().controlSize(.small)}
                Button{Task{await loadRefs()}}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.borderless)
                    .disabled(loadingRefs || comparing).iconHelp(L10n.text("Relire les références locales", "Reload local references"))
            }
            if !refsError.isEmpty {
                Label(refsError,systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
        }.padding(.horizontal,16).padding(.vertical,12)
    }
    private func pin(_ commit:ComparisonCommit,side:String)->some View {
        HStack(alignment:.center,spacing:5){
            Text(side).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(commit.name).font(.caption.weight(.medium)).lineLimit(1).truncationMode(.middle)
            Text(commit.shortHash).font(.caption.monospaced()).foregroundStyle(.secondary)
            Button{
                NSPasteboard.general.clearContents();NSPasteboard.general.setString(commit.hash,forType:.string)
            }label:{Image(systemName:"doc.on.doc").font(.caption2)}
                .buttonStyle(.borderless).iconHelp(L10n.text("Copier le SHA complet : ", "Copy full SHA: ")+commit.hash)
        }.padding(.horizontal,8).padding(.vertical,6)
            .background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:6)).help(commit.hash)
    }
    private func metric(_ value:String,_ title:String,color:Color = .primary)->some View{
        VStack(alignment:.leading,spacing:4){
            Text(value).font(.system(size:21,weight:.semibold,design:.rounded)).foregroundStyle(color)
                .monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func resultSummary(_ result:ReferenceComparisonResult)->some View {
        VStack(alignment:.leading,spacing:10){
            HStack{
                pin(result.left,side:"BASE")
                Image(systemName:"arrow.right").font(.caption).foregroundStyle(.secondary)
                pin(result.right,side:"CIBLE")
                Spacer(minLength:4)
                Text(L10n.text("Instantanés figés", "Pinned snapshots")).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            }
            HStack(spacing:14){
                metric("\(result.leftOnly)",L10n.text("Commits côté base", "Base-side commits"))
                Divider().frame(height:32)
                metric("\(result.rightOnly)",L10n.text("Commits côté cible", "Target-side commits"))
                Divider().frame(height:32)
                metric("\(result.files.count)",L10n.text("Fichiers différents", "Changed files"))
                Divider().frame(height:32)
                metric("+\(result.added)",L10n.text("Lignes ajoutées", "Added lines"),color:.green)
                Divider().frame(height:32)
                metric("−\(result.deleted)",L10n.text("Lignes supprimées", "Deleted lines"),color:.red)
            }
            if dirtySelection{
                Label(L10n.text("Les champs ont changé : clique sur Comparer pour actualiser les résultats.", "Fields changed: click Compare to refresh results."),systemImage:"exclamationmark.circle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }.padding(.horizontal,16).padding(.vertical,12).background(.bar)
    }
    private func resultContent(_ result:ReferenceComparisonResult)->some View {
        VStack(spacing:0){
            resultSummary(result)
            Divider()
            if result.files.isEmpty{
                ContentUnavailableView(L10n.text("Aucune différence de fichiers", "No file differences"),systemImage:"checkmark.circle",description:Text(L10n.text("Les deux instantanés contiennent le même contenu suivi, même si leurs historiques peuvent différer.", "Both snapshots contain the same tracked content, even if histories differ.")))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }else{
                HSplitView{
                    filesPanel(result).frame(minWidth:255,idealWidth:300,maxWidth:440)
                    patchPanel.frame(minWidth:440,maxWidth:.infinity,maxHeight:.infinity)
                }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func visibleFiles(_ result:ReferenceComparisonResult)->[ReviewFile] {
        let q=fileFilter.trimmingCharacters(in:.whitespacesAndNewlines)
        return result.files.filter{file in
            (kindFilter==nil || file.kind==kindFilter) &&
            (q.isEmpty || file.path.localizedCaseInsensitiveContains(q) || file.oldPath?.localizedCaseInsensitiveContains(q)==true)
        }
    }
    private func filesPanel(_ result:ReferenceComparisonResult)->some View {
        let shown=visibleFiles(result)
        return VStack(spacing:0){
            HStack{
                Text(L10n.text("Fichiers", "Files")).font(.headline)
                Text("\(shown.count) / \(result.files.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Menu{
                    Button(L10n.text("Toutes les modifications", "All changes")){kindFilter=nil}
                    Divider()
                    ForEach(ChangeKind.allCases.filter{kind in result.files.contains{$0.kind==kind}},id:\.self){kind in
                        Button(kind.plural){kindFilter=kind}
                    }
                }label:{
                    Label(kindFilter?.plural ?? L10n.text("Tous", "All"),systemImage:"line.3.horizontal.decrease")
                        .font(.caption)
                }.menuStyle(.borderlessButton).fixedSize()
            }.padding(10)
            HStack(spacing:6){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(L10n.text("Filtrer les fichiers…", "Filter files…"),text:$fileFilter).textFieldStyle(.plain).font(.caption)
                if !fileFilter.isEmpty{Button{fileFilter=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Effacer le filtre des fichiers", "Clear file filter"))}
            }.padding(7).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:6))
                .padding(.horizontal,10).padding(.bottom,8)
            Divider()
            if shown.isEmpty{
                ContentUnavailableView.search(text:fileFilter).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else{
                ScrollView{
                    LazyVStack(spacing:3){
                        ForEach(shown){file in
                            Button{loadFile(file,result:result)}label:{
                                ReviewFileRow(file:file,selected:selectedFile?.id==file.id)
                            }.buttonStyle(.plain)
                        }
                    }.padding(6)
                }
            }
        }
    }
    private var patchPanel:some View {
        VStack(spacing:0){
            if let file=selectedFile{
                HStack(spacing:10){
                    FileKindIcon(kind:file.kind,size:31)
                    VStack(alignment:.leading,spacing:3){
                        Text(file.path).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                            .help(file.path)
                        if let old=file.oldPath{Text(old+" → "+file.path).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2).truncationMode(.middle).help(old+" → "+file.path)}
                        else{Text(file.kind.title).font(.caption).foregroundStyle(.secondary)}
                    }
                    Spacer(minLength:6)
                    LineDelta(adds:file.additions,deletes:file.deletions,binary:file.binary)
                    if let patch, !patch.text.isEmpty{
                        Button{
                            NSPasteboard.general.clearContents();NSPasteboard.general.setString(patch.text,forType:.string)
                            copied=true
                        }label:{Label(copied ? L10n.text("Copié", "Copied"):L10n.text("Copier", "Copy"),systemImage:copied ? "checkmark":"doc.on.doc")}
                            .buttonStyle(.borderless).help(patch.truncated ? L10n.text("Copier l’aperçu tronqué", "Copy truncated preview"):L10n.text("Copier le diff", "Copy diff"))
                    }
                }.padding(11)
                Divider()
                if loadingPatch{ProgressView(L10n.text("Lecture du diff…", "Reading diff…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if !patchError.isEmpty{
                    ContentUnavailableView(L10n.text("Diff indisponible", "Diff unavailable"),systemImage:"exclamationmark.triangle",description:Text(patchError))
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }else if let patch{
                    if patch.truncated{
                        Label(L10n.text("Aperçu limité aux 160 000 premiers caractères.", "Preview limited to first 160,000 characters."),systemImage:"info.circle")
                            .font(.caption).foregroundStyle(.secondary).padding(7)
                            .frame(maxWidth:.infinity,alignment:.leading).background(.bar)
                    }
                    if patch.text.isEmpty{
                        ContentUnavailableView(L10n.text("Aucun diff textuel", "No text diff"),systemImage:"doc").frame(maxWidth:.infinity,maxHeight:.infinity)
                    }else{
                        DiffDisplay(diff:patch.text,kind:file.kind)
                    }
                }
            }else{
                ContentUnavailableView(L10n.text("Sélectionne un fichier", "Select a file"),systemImage:"doc.text.magnifyingglass")
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
    }
    private var footer:some View {
        HStack(spacing:7){
            Image(systemName:"lock.shield").foregroundStyle(.secondary)
            Text(L10n.text("Aucun changement dans le dépôt. Aucun accès réseau.", "No repository changes. No network access.")).font(.caption2).foregroundStyle(.secondary)
            Spacer()
        }.padding(.horizontal,16).padding(.vertical,9)
    }

    @MainActor private func loadRefs()async{
        guard !loadingRefs else{return}
        loadingRefs=true
        defer{loadingRefs=false}
        let result=await Task.detached(priority:.utility){Result{try ReferenceComparison.loadRefs(repo)}}.value
        switch result{
        case .success(let values):refs=values;refsError=""
        case .failure(let error):refsError=error.localizedDescription
        }
    }
    private func swap(){
        let reverse=dirtySelection ? nil:comparison
        let oldLeft=leftInput
        leftInput=rightInput;rightInput=oldLeft
        if canCompare{beginComparison(reversing:reverse)}
    }
    private func beginComparison(reversing previous:ReferenceComparisonResult?=nil){
        guard canCompare else{return}
        let a=leftInput,b=rightInput,token=UUID()
        compareToken=token;patchToken=UUID();comparing=true
        errorText="";patchError="";patch=nil;selectedFile=nil;comparison=nil
        loadingPatch=false;fileFilter="";kindFilter=nil;copied=false
        let path=repo
        Task{
            let result=await Task.detached(priority:.userInitiated){
                Result{
                    if let previous{return try ReferenceComparison.reverse(path,comparison:previous)}
                    return try ReferenceComparison.compare(path,left:a,right:b)
                }
            }.value
            guard compareToken==token else{return}
            comparing=false
            switch result{
            case .success(let value):
                comparison=value
                if let first=value.files.first{loadFile(first,result:value)}
            case .failure(let error):errorText=error.localizedDescription
            }
        }
    }
    private func loadFile(_ file:ReviewFile,result:ReferenceComparisonResult){
        let token=UUID(),path=repo
        selectedFile=file;patchToken=token;patch=nil;patchError="";loadingPatch=true;copied=false
        Task{
            let output=await Task.detached(priority:.utility){
                Result{ComparisonPatch(try ReferenceComparison.file(path,comparison:result,file:file))}
            }.value
            guard patchToken==token else{return}
            loadingPatch=false
            switch output{
            case .success(let value):patch=value
            case .failure(let error):patchError=error.localizedDescription
            }
        }
    }
}
