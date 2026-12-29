import Foundation
@main struct WorkspaceUXSmoke {
    static func main()throws{
        func check(_ condition:Bool,_ what:String)throws{guard condition else{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        var s=GitSnapshot()
        s.branch="feature/demo";s.head="abc";s.remotes=["origin"];s.upstream="origin/feature/demo";s.remote="origin";s.mergeRef="refs/heads/feature/demo";s.fetchedHead="old"
        try check(RemoteState(s) == .upToDate && WorkspaceActions.canPull(s,rebase:false) && WorkspaceActions.canPush(s) && WorkspaceActions.canLease(s),"tracked branch controls")
        s.ahead=2;s.behind=1
        try check(RemoteState(s) == .diverged && !WorkspaceActions.canPull(s,rebase:false) && WorkspaceActions.canPull(s,rebase:true),"divergence requires explicit rebase or other integration")
        s.files=[GitFile(code:" M",path:"file",oldPath:nil)]
        try check(!WorkspaceActions.canPull(s,rebase:true) && WorkspaceActions.pullUnavailableReason(s,rebase:true)?.contains("stash")==true && WorkspaceActions.canPush(s),"uncommitted files block pull with explanation but do not prevent committed push")
        s.operation="merge"
        try check(!WorkspaceActions.canPush(s) && !WorkspaceActions.canLease(s),"operation prevents pushes")
        s.operation="";s.branch="main"
        try check(!WorkspaceActions.canLease(s),"protected branch cannot force push")
        s.branch="feature/demo";s.upstream="";s.fetchedHead=""
        try check(RemoteState(s) == .unpublished && !WorkspaceActions.canPull(s,rebase:false) && !WorkspaceActions.canLease(s),"unpublished branch is distinct")
        s.remotes=[]
        try check(RemoteState(s) == .localOnly && !WorkspaceActions.canPush(s) && WorkspaceActions.pushUnavailableReason(s) != nil,"local-only state and stale remote config disallow push")
        s.branch="HEAD détachée"
        try check(RemoteState(s) == .detached && !WorkspaceActions.canPush(s),"detached state blocks push")
        var order=RepositoryOrder()
        order.visit("/b/repo");order.visit("/a/repo");order.toggleFavorite("/c/docs")
        try check(order.ordered(["/b/repo","/a/repo","/c/docs","/d/alpha"])==["/c/docs","/a/repo","/b/repo","/d/alpha"],"favorites then recently opened without duplication")
        order.remove("/c/docs");order.visit("/b/repo")
        try check(order.ordered(["/b/repo","/a/repo"])==["/b/repo","/a/repo"],"removed locations not shown and recent order retained")
        let entries=[QuickEntry(target:.command(.head),title:"Afficher HEAD",subtitle:"Commit actuel",icon:"location"),
                     QuickEntry(target:.command(.pull),title:"Récupérer (Pull)",subtitle:"Branche distante",icon:"cloud"),
                     QuickEntry(target:.repository("/tmp/alpha"),title:"Alpha",subtitle:"Dépôt de test",icon:"folder")]
        try check(QuickSearch.matches(entries,query:"recuperer branche").map(\.id)==[.command(.pull)],"search handles accents and multiple words")
        try check(QuickSearch.matches(entries,query:"alpha").first?.id == .repository("/tmp/alpha"),"repository searchable")
        print("ALL WORKSPACE UX CHECKS PASSED")
    }
}
