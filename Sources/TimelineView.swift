import SwiftUI
import AppKit

struct TimelineRequest:Identifiable {
    enum Kind {case reflog;case file(path:String,ref:String)}
    let id=UUID()
    let repo:String
    let kind:Kind
    var title:String{switch kind{case .reflog:return "Récupération Git";case .file:return "Historique du fichier"}}
    var subtitle:String{switch kind{case .reflog:return "Retrouvez les commits précédents, même après un rebase ou un reset. La récupération crée une branche locale sans changer vos fichiers.";case .file(let path,_):return path}}
    var isRecovery:Bool{if case .reflog=kind{return true};return false}
}

struct TimelineView:View {
    let request:TimelineRequest
    let canRecover:Bool
    let onInspect:(TimelineEntry)->Void
    let onRecover:(TimelineEntry)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var entries:[TimelineEntry]=[]
    @State private var selected:Int?
    @State private var loading=true
    @State private var error=""
    @State private var search=""
    private var filtered:[TimelineEntry]{
        guard !search.isEmpty else{return entries}
        return entries.filter{e in [e.commit.hash,e.commit.subject,e.commit.author,e.action,e.reference].contains{$0.localizedCaseInsensitiveContains(search)}}
    }
    private var choice:TimelineEntry? {entries.first{$0.id==selected}}
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            heading
            Divider()
            searchBar
            if loading {
                ProgressView("Lecture de l’historique…").frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if !error.isEmpty{
                ContentUnavailableView("Historique indisponible",systemImage:"exclamationmark.triangle",description:Text(error)).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if filtered.isEmpty{
                ContentUnavailableView(search.isEmpty ? "Aucune entrée":"Aucun résultat",systemImage:"clock").frame(maxWidth:.infinity,maxHeight:.infinity)
            }else{
                List(filtered,selection:$selected){entry in timelineRow(entry).tag(entry.id)}
                    .listStyle(.inset)
            }
            Divider()
            footer
        }.frame(minWidth:760,minHeight:520).task{
            let repo=request.repo
            let kind=request.kind
            let result=await Task.detached(priority:.utility){Result{switch kind{case .reflog:return try GitTimeline.reflog(repo);case .file(let path,let ref):return try GitTimeline.file(repo,path:path,ref:ref)}}}.value
            if Task.isCancelled{return}
            loading=false
            switch result{case .success(let list):entries=list;selected=list.first?.id
            case .failure(let e):error=e.localizedDescription}
        }
    }
    private var heading:some View{
        HStack(alignment:.top,spacing:12){
            Image(systemName:request.isRecovery ? "clock.arrow.circlepath":"doc.text.magnifyingglass").font(.system(size:26)).foregroundStyle(.tint)
            VStack(alignment:.leading,spacing:5){Text(request.title).font(.title2.weight(.semibold));Text(request.subtitle).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled)}
            Spacer()
        }.padding(18)
    }
    private var searchBar:some View{
        HStack{Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField("Rechercher par commit, SHA ou auteur",text:$search).textFieldStyle(.plain);Spacer();Text("\(filtered.count) / \(entries.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}.padding(12)
    }
    private func timelineRow(_ entry:TimelineEntry)->some View{
        HStack(alignment:.top,spacing:12){
            Image(systemName:request.isRecovery ? "arrow.uturn.backward.circle":"point.topleft.down.to.point.bottomright.curvepath").foregroundStyle(.secondary).padding(.top,3)
            VStack(alignment:.leading,spacing:5){
                Text(entry.action.isEmpty ? entry.commit.subject:entry.action).font(.subheadline.weight(.semibold)).lineLimit(2)
                if !entry.action.isEmpty{Text(entry.commit.subject).font(.caption).foregroundStyle(.secondary).lineLimit(1)}
                Text(entry.reference.isEmpty ? entry.commit.author : entry.reference).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment:.trailing,spacing:5){Text(entry.commit.short).font(.caption.monospaced());if entry.reference.isEmpty{Text(Date(timeIntervalSince1970:entry.commit.timestamp),style:.date).font(.caption2).foregroundStyle(.secondary)}}
        }.padding(.vertical,5)
    }
    private var footer:some View{
        HStack(spacing:10){
            Text("250 entrées maximum · lecture locale").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Fermer"){dismiss()}.keyboardShortcut(.cancelAction)
            Button("Inspecter le commit"){if let choice{onInspect(choice)}}.disabled(choice==nil)
            if request.isRecovery{Button("Créer une branche de secours…"){if let choice{onRecover(choice)}}.buttonStyle(.borderedProminent).disabled(choice==nil || !canRecover)}
        }.padding(14)
    }
}
