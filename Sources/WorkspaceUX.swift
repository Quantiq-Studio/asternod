import Foundation

/// What we know from the last local snapshot; never claims to query the remote.
enum RemoteState:String,Equatable,Sendable {
    case detached,unborn,localOnly,unpublished,upToDate,ahead,behind,diverged
    init(_ snapshot:GitSnapshot){
        if snapshot.branch=="HEAD détachée"{self = .detached}
        else if snapshot.head.isEmpty{self = .unborn}
        else if snapshot.remotes.isEmpty && snapshot.upstream.isEmpty{self = .localOnly}
        else if snapshot.upstream.isEmpty{self = .unpublished}
        else if snapshot.ahead>0 && snapshot.behind>0{self = .diverged}
        else if snapshot.ahead>0{self = .ahead}
        else if snapshot.behind>0{self = .behind}
        else{self = .upToDate}
    }
    var title:String{
        switch self{
        case .detached:return L10n.text("HEAD détachée", "Detached HEAD")
        case .unborn:return L10n.text("Premier commit requis", "First commit required")
        case .localOnly:return L10n.text("Dépôt local", "Local repository")
        case .unpublished:return L10n.text("Branche non suivie", "Untracked branch")
        case .upToDate:return L10n.text("Commits à jour · état connu", "Commits up to date · last known state")
        case .ahead:return L10n.text("Commits à envoyer", "Commits to push")
        case .behind:return L10n.text("Commits à récupérer", "Commits to pull")
        case .diverged:return L10n.text("Historique divergent", "Divergent history")
        }
    }
    var icon:String{
        switch self{
        case .detached:return "exclamationmark.triangle"
        case .unborn:return "circle.dashed"
        case .localOnly:return "internaldrive"
        case .unpublished:return "cloud"
        case .upToDate:return "checkmark.circle"
        case .ahead:return "arrow.up.circle"
        case .behind:return "arrow.down.circle"
        case .diverged:return "arrow.triangle.branch"
        }
    }
}
enum WorkspaceActions{
    /// Clear the draft from a successful Git operation, not a localized status message.
    static func didFinishCommit(args:[String],status:Int32)->Bool{status==0 && args.first=="commit"}
    static func pullUnavailableReason(_ s:GitSnapshot,rebase:Bool)->String?{
        if !s.operation.isEmpty || s.conflicts>0{return L10n.text("Termine ou annule l’opération Git en cours.", "Finish or abort the current Git operation.")}
        if s.branch=="HEAD détachée" || s.head.isEmpty{return L10n.text("Sélectionne une branche avec au moins un commit.", "Select a branch with at least one commit.")}
        if s.upstream.isEmpty{return L10n.text("Aucune branche distante suivie.", "No tracked remote branch.")}
        if s.dirty{return L10n.text("Fais un commit ou un stash des modifications locales.", "Commit or stash local changes first.")}
        if !rebase && RemoteState(s) == .diverged{return L10n.text("Historiques divergents : utilise un rebase explicite ou une fusion.", "Divergent histories: use an explicit rebase or merge.")}
        return nil
    }
    static func canPull(_ s:GitSnapshot,rebase:Bool)->Bool{pullUnavailableReason(s,rebase:rebase)==nil}
    static func pushUnavailableReason(_ s:GitSnapshot)->String?{
        if !s.operation.isEmpty || s.conflicts>0{return L10n.text("Termine ou annule l’opération Git en cours.", "Finish or abort the current Git operation.")}
        if s.head.isEmpty{return L10n.text("Crée d’abord un commit.", "Create a commit first.")}
        if s.branch=="HEAD détachée"{return L10n.text("Sélectionne une branche locale.", "Select a local branch.")}
        if s.remotes.isEmpty{return L10n.text("Aucun dépôt distant configuré.", "No remote configured.")}
        guard let (remote,_)=try? s.pushDestination(),s.remotes.contains(remote) else{return L10n.text("Configure la destination de cette branche.", "Configure the destination for this branch.")}
        return nil
    }
    static func canPush(_ s:GitSnapshot)->Bool{pushUnavailableReason(s)==nil}
    static func canLease(_ s:GitSnapshot)->Bool{
        guard canPush(s),let (remote,ref)=try? s.pushDestination(),!s.upstream.isEmpty,!s.fetchedHead.isEmpty,s.remote==remote,s.mergeRef==ref else{return false}
        let protected:Set<String>=["main","master","develop","production","staging","release"]
        return !protected.contains(s.branch) && !protected.contains(String(ref.dropFirst("refs/heads/".count)))
    }
}
struct RepositoryOrder:Sendable {
    var favorites:[String]=[]
    var recent:[String]=[]
    mutating func visit(_ path:String){
        recent.removeAll{$0==path};recent.insert(path,at:0)
        if recent.count>12{recent=Array(recent.prefix(12))}
    }
    mutating func toggleFavorite(_ path:String){
        if favorites.contains(path){favorites.removeAll{$0==path}}else{favorites.append(path)}
    }
    mutating func remove(_ path:String){favorites.removeAll{$0==path};recent.removeAll{$0==path}}
    func ordered(_ paths:[String])->[String]{
        let valid=Set(paths)
        var seen=Set<String>()
        return (favorites+recent+paths.sorted{a,b in
            let an=URL(fileURLWithPath:a).lastPathComponent
            let bn=URL(fileURLWithPath:b).lastPathComponent
            let comparison=an.localizedStandardCompare(bn)
            return comparison == .orderedSame ? a<b : comparison == .orderedAscending
        }).filter{valid.contains($0) && seen.insert($0).inserted}
    }
}
enum QuickCommand:String,CaseIterable,Sendable {
    case changes,head,search,fetch,pull,pullRebase,push,stash,recovery,reveal,clone,newBranch,compare,interactiveRebase,stashPreview
}
enum QuickTarget:Hashable,Sendable{
    case command(QuickCommand),repository(String),branch(GitBranch)
}
struct QuickEntry:Identifiable,Sendable {
    let target:QuickTarget
    let title:String
    let subtitle:String
    let icon:String
    var keywords:String=""
    var enabled=true
    var shortcutLabel:String?=nil
    var id:QuickTarget{target}
}
enum QuickSearch{
    static func matches(_ entries:[QuickEntry],query:String)->[QuickEntry]{
        let terms=query.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:.current).split(whereSeparator:\.isWhitespace).map(String.init)
        guard !terms.isEmpty else{return entries}
        let matches=entries.enumerated().compactMap{index,entry -> (Int,Int,QuickEntry)? in
            let title=entry.title.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:.current)
            let rest=(entry.subtitle+" "+entry.keywords).folding(options:[.caseInsensitive,.diacriticInsensitive],locale:.current)
            guard terms.allSatisfy({title.contains($0) || rest.contains($0)}) else{return nil}
            let score=terms.reduce(0){$0+(title.hasPrefix($1) ? 4:title.contains($1) ? 2:0)}
            return(index,score,entry)
        }
        return matches.sorted{$0.1==$1.1 ? $0.0<$1.0 : $0.1>$1.1}.map{$0.2}
    }
}

/// Recognize local repository access failures without treating remote SSH/HTTP
/// authentication errors or normal Git failures as macOS file permissions.
enum RepositoryAccessIssue: Equatable, Sendable {
    case denied
    static func classify(_ diagnostic:String)->Self? {
        let d=diagnostic.lowercased()
        let denied=d.contains("operation not permitted") || d.contains("permission denied") || d.contains("not have permission") || d.contains("permission to access")
        guard denied else{return nil}
        let local=d.contains("current working directory") || d.contains("cannot change to") || d.contains("could not open directory") || d.contains("unable to access '.git/") || d.contains("unable to read") || d.contains("cannot open .git/") || d.contains("cannot open '.git/")
        return local ? .denied : nil
    }
}
/// A denied repository is paused until an explicit, read-only retry. This is
/// intentionally session-local: it never changes or claims an OS permission.
struct RepositoryAccessRecovery: Equatable, Sendable {
    private(set) var blocked:[String:String]=[:]
    func mayRead(_ path:String,explicitRetry:Bool=false)->Bool{explicitRetry || blocked[path]==nil}
    mutating func record(_ diagnostic:String,for path:String){
        if RepositoryAccessIssue.classify(diagnostic) != nil {blocked[path]=diagnostic}
    }
    mutating func recovered(_ path:String){blocked.removeValue(forKey:path)}
}
