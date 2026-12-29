import Foundation
@main struct TimelineSafetySmoke {
    static func main()throws{
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("Asternod-timeline-"+UUID().uuidString)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:folder)}
        let repo=folder.resolvingSymlinksInPath().path
        @discardableResult func g(_ a:[String])throws->String{try Git.checked(repo,a)}
        func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
        func check(_ cond:Bool,_ what:String)throws{if !cond{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        func snap()throws->GitSnapshot{try GitSnapshot.load(repo)}
        try g(["init","--initial-branch=main"])
        try g(["config","user.name","Fixture"])
        try g(["config","user.email","fixture@example.invalid"])
        try write("a[1].txt","literal\n")
        try write("a1.txt","other\n")
        try g(["add","-A"]);try g(["commit","-m","Initial files"])
        let first=try snap().head
        try write("a[1].txt","literal changed\n")
        try write("a1.txt","other changed\n")
        var s=try snap()
        let literal=s.files.first{$0.path=="a[1].txt"}!
        let patch=try GitPartial.raw(repo,path:literal.path,staged:false)
        try check(patch.contains("+literal changed") && !patch.contains("other changed"),"literal diff path excludes glob-like sibling")
        try g(GitSafety.stageArgs(literal));s=try snap()
        try check(s.files.first{$0.path=="a[1].txt"}?.staged==true && s.files.first{$0.path=="a1.txt"}?.staged==false,"stage selects only literal filename")
        try g(GitSafety.unstageArgs(s.files.first{$0.path==literal.path}!,unborn:false))
        s=try snap();try check(s.files.allSatisfy{!$0.staged},"unstage selects literal file only")
        try g(["add","-A"]);try g(["commit","-m","Two changes"])
        let review=try GitReview.commit(repo,"HEAD")
        let diff=try GitReview.file(repo,review:review,file:review.files.first{$0.path=="a[1].txt"}!,branch:false)
        try check(diff.contains("+literal changed") && !diff.contains("other changed"),"commit review selects exact path")
        try g(["mv","a[1].txt","renamed.txt"])
        s=try snap()
        let rename=s.files.first{$0.path=="renamed.txt"}!
        try check(rename.oldPath=="a[1].txt" && rename.staged,"staged rename detected")
        try g(GitSafety.unstageArgs(rename,unborn:false));s=try snap()
        try check(!s.files.contains(where:\.staged),"unstaging rename clears both paths")
        try g(["add","-A"]);try g(["commit","-m","Rename literal"])
        let history=try GitTimeline.file(repo,path:"renamed.txt",ref:"HEAD")
        try check(history.count==3 && history.first?.commit.subject=="Rename literal" && history.last?.commit.hash==first,"file history follows rename across exact path")
        let old=try GitTimeline.file(repo,path:"a[1].txt",ref:first)
        try check(old.count==1 && old.first?.commit.hash==first,"file history uses pinned revision")
        let head=try snap().head
        let ref=try GitTimeline.reflog(repo)
        try check(ref.count>=3 && ref.first?.commit.hash==head && ref.contains{$0.commit.hash==first},"reflog returns recent HEAD and older commit")
        let rescue=GitTimeline.recoveryName(first)
        try g(["branch","--",rescue,first]);s=try snap()
        try check(s.head==head && s.branch=="main" && !s.dirty,"recovery branch leaves worktree, index and HEAD untouched")
        let recovered=try g(["rev-parse","--verify","refs/heads/"+rescue]).trimmingCharacters(in:.whitespacesAndNewlines)
        try check(recovered==first,"rescue branch points to exact old commit")
        try write("a1.txt","stash A\n");try g(["stash","push","-m","A"]);s=try snap()
        let stashA=s.stashes.first!
        try check(GitSafety.isOID(stashA.oid),"stash includes immutable object ID")
        try write("a1.txt","stash B\n");try g(["stash","push","-m","B"])
        var rejected=false
        do{_ = try GitSafety.applyStash(repo,action:StashAction(stash:stashA,pop:true))}catch{rejected=true}
        s=try snap();try check(rejected && !s.dirty && s.stashes.count==2,"stale stash selector refused without mutation")
        let stashB=s.stashes.first!
        let applied=try GitSafety.applyStash(repo,action:StashAction(stash:stashB,pop:false))
        s=try snap();try check(applied.ok && s.dirty && s.stashes.count==2,"apply uses immutable stash and retains list")
        try g(["restore","--","a1.txt"])
        let popped=try GitSafety.applyStash(repo,action:StashAction(stash:stashB,pop:true))
        s=try snap();try check(popped.ok && s.stashes.count==1 && s.stashes.first?.oid==stashA.oid,"pop removes selected stash only after application")
        print("ALL TIMELINE AND SAFETY CHECKS PASSED")
    }
}
