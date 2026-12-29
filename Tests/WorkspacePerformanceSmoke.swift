import Foundation
@main struct WorkspacePerformanceSmoke {
    static func main()throws{
        func check(_ condition:Bool,_ what:String)throws{guard condition else{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        func git(_ repo:String,_ args:[String])throws->String{try Git.checked(repo,args)}
        func write(_ repo:String,_ path:String,_ text:String)throws{try text.write(toFile:repo+"/"+path,atomically:true,encoding:.utf8)}
        func make(_ repo:String)throws{
            try FileManager.default.createDirectory(atPath:repo,withIntermediateDirectories:false)
            _=try git(repo,["init","--initial-branch=main"]);_=try git(repo,["config","user.name","Fixture"]);_=try git(repo,["config","user.email","fixture@example.invalid"]);_=try git(repo,["config","core.hooksPath","/dev/null"]);_=try git(repo,["config","commit.gpgsign","false"])
        }
        let base="/private/tmp/asternod-workspace-perf-test-"+UUID().uuidString
        try FileManager.default.createDirectory(atPath:base,withIntermediateDirectories:false)
        defer{try? FileManager.default.removeItem(atPath:base)}
        let repo=base+"/repo";try make(repo)
        let unborn=try GitSnapshot.load(repo)
        try check(unborn.branch=="main" && unborn.head.isEmpty && unborn.files.isEmpty && unborn.operation.isEmpty,"unborn branch preserved")
        let path=" leading space\twith\nnewline.txt",renamed=" renamed\twith\nnewline.txt",untracked="untracked [*] space.txt"
        try write(repo,path,"aaa\nbbb\nccc\n")
        try write(repo,"tracked","base\n")
        _=try git(repo,["add","--",path,"tracked"]);_=try git(repo,["commit","-m","base"])
        _=try git(repo,["switch","-c","feature/name.with.dot"])
        _=try git(repo,["mv","--",path,renamed])
        try write(repo,renamed,"aaa\nbbb\nccc\nworking extra\n")
        try write(repo,"tracked","staged\n")
        _=try git(repo,["add","--","tracked"])
        try write(repo,"tracked","staged\nworking extra\n")
        try write(repo,untracked,"untracked\n")
        let snap=try GitSnapshot.load(repo)
        let legacy=legacyStatus(repo)
        try check(snap.files==legacy,"porcelain-v2 exact staged/unstaged/rename/untracked parity including tabs, spaces and newlines")
        let summary=GitSnapshot.parseSummary(Git.read(repo,["status","--porcelain=v2","--branch","-z","--untracked-files=all"]).text)
        try check(summary.branch==snap.branch && summary.changes==snap.files.count && summary.ahead==snap.ahead && summary.behind==snap.behind,"lightweight summary counts rename only once without allocating file records")
        try check(snap.files.contains{$0.path==renamed && $0.oldPath==path && $0.code=="RM"},"rename's old pathname and staged/unstaged flags intact")
        try check(snap.files.contains{$0.path==untracked && $0.untracked},"literal untracked name intact")
        try check(snap.indexSummary==Git.read(repo,["diff","--cached","--raw","--no-abbrev","-z","--no-ext-diff"]).text,"exact staged raw fingerprint parity")
        try check(snap.workingNumstat==Git.read(repo,["diff","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text && snap.stagedNumstat==Git.read(repo,["diff","--cached","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text,"visual numstat parity")
        _=try git(repo,["add","-A"]);_=try git(repo,["commit","-m","changes"])
        _=try git(repo,["branch","--set-upstream-to","main"])
        let tracked=try GitSnapshot.load(repo)
        try check(tracked.branch=="feature/name.with.dot" && tracked.upstream=="main" && tracked.remote=="." && tracked.mergeRef=="refs/heads/main" && tracked.ahead==1 && tracked.behind==0 && tracked.fetchedHead==Git.read(repo,["rev-parse","main"]).trimmed,"exact local upstream metadata with dotted branch")
        try check(tracked.indexSummary.isEmpty && tracked.workingNumstat.isEmpty && tracked.stagedNumstat.isEmpty,"clean index and visual numstat")
        try write(repo,"stash-only","stash check\n")
        _=try git(repo,["stash","push","-u","-m","fixture stash"])
        let stashed=try GitSnapshot.load(repo)
        try check(stashed.stashes.count==1 && stashed.stashes[0].ref=="stash@{0}" && !stashed.dirty && stashed.graphRevision != tracked.graphRevision,"stash list and ref invalidation preserved")
        _=try git(repo,["stash","pop"])
        try FileManager.default.removeItem(atPath:repo+"/stash-only")
        try check((try GitSnapshot.load(repo)).stashes.isEmpty,"deleted stash ref clears summary")
        _=try git(repo,["tag","metadata-tag"])
        let tagged=try GitSnapshot.load(repo)
        try check(tagged.graphRevision != tracked.graphRevision,"tag changes invalidate graph keep same HEAD")
        _=try git(repo,["tag","-d","metadata-tag"])
        try check(try GitSnapshot.load(repo).graphRevision==tracked.graphRevision,"tag deletion restores exact graph revision")
        _=try git(repo,["branch","moving","main"])
        let refBefore=try GitSnapshot.load(repo)
        _=try git(repo,["branch","-f","moving","HEAD"])
        let refAfter=try GitSnapshot.load(repo)
        try check(refBefore.graphRevision != refAfter.graphRevision && refBefore.head==refAfter.head,"other branch move invalidates graph even when HEAD unchanged")
        _=try git(repo,["branch","--unset-upstream"])
        _=try git(repo,["config","branch.feature/name.with.dot.remote","origin"])
        _=try git(repo,["config","branch.feature/name.with.dot.merge","refs/heads/does-not-exist"])
        let missing=try GitSnapshot.load(repo)
        try check(missing.upstream.isEmpty && missing.fetchedHead.isEmpty && missing.remote=="origin" && missing.mergeRef=="refs/heads/does-not-exist","deleted/missing upstream doesn't permit lease but preserves push config")
        _=try git(repo,["switch","--detach","HEAD"])
        let detached=try GitSnapshot.load(repo)
        try check(detached.branch=="HEAD détachée" && !detached.head.isEmpty,"detached branch preserved")
        // Test a real linked worktree in conflict, not a fake marker file.
        _=try git(repo,["switch","main"])
        let linked=base+"/worktree"
        _=try git(repo,["worktree","add","-b","worktree-feature",linked,"main"])
        try write(linked,"tracked","worktree conflict\n");_=try git(linked,["add","tracked"]);_=try git(linked,["commit","-m","local conflict"])
        try write(repo,"tracked","upstream conflict\n");_=try git(repo,["add","tracked"]);_=try git(repo,["commit","-m","upstream conflict"])
        let pause=Git.run(linked,["rebase","main"])
        try check(!pause.ok,"real linked-worktree conflict created")
        let conflict=try GitSnapshot.load(linked)
        try check(conflict.operation=="rebase" && conflict.conflicts==1 && conflict.files==legacyStatus(linked),"linked worktree operation and conflict status from correct Git directory")
        try check((try GitSnapshot.load(repo)).operation.isEmpty,"main worktree not misidentified as in rebase")
        _=try git(linked,["rebase","--abort"])
        try check((try GitSnapshot.load(linked)).operation.isEmpty,"operation marker disappears on abort")
        // Compare indexed graph route construction and compact production rows.
        let width=24,depth=7
        var commits:[GraphCommit]=[]
        for d in 0..<depth{for b in 0..<width{
            let id=b*depth+d+1
            commits.append(GraphCommit(hash:String(id),parents:[d==depth-1 ? "0":String(id+1)],short:String(id),subject:"topic",author:"Fixture",timestamp:0,refs:[]))
        }}
        commits.append(GraphCommit(hash:"0",parents:[],short:"0",subject:"Base",author:"Fixture",timestamp:0,refs:[]))
        let reference=legacyLayout(commits)
        let retained=GitGraph.layout(commits,retainLaneStates:true)
        let compact=GitGraph.layout(commits,retainLaneStates:false)
        try check(reference.count==retained.count && zip(reference,retained).allSatisfy{a,b in a.node==b.node && a.color==b.color && a.routes==b.routes && a.before==b.before && a.after==b.after && a.columns==b.columns},"wide indexed graph exact route/lane parity vs original algorithm")
        try check(zip(retained,compact).allSatisfy{a,b in a.node==b.node && a.color==b.color && a.routes==b.routes && a.columns==b.columns && b.before.isEmpty && b.after.isEmpty},"production graph keeps routes/width but releases intermediate lanes")
        let key=ReviewDiffPresentation.Key(raw:"diff --git a/x b/x\n@@ -1,2 +1,2 @@\n-old\n+new\n context\n",sideBySide:false)
        let unified=ReviewDiffPresentation.prepare(key)
        let split=ReviewDiffPresentation.prepare(ReviewDiffPresentation.Key(raw:key.raw,sideBySide:true),reusing:unified)
        try check(unified.additions==1 && unified.deletions==1 && unified.hasTextChanges && unified.pairs.isEmpty && split.pairs.count==ReviewDiff.pairs(unified.lines).count,"cached diff presentation preserves counts and mode, pairs only when needed")
        let binary=ReviewDiffPresentation.prepare(ReviewDiffPresentation.Key(raw:"Binary files a and b differ\n",sideBySide:true),reusing:split)
        try check(binary.binary && binary.lines.isEmpty && binary.pairs.isEmpty,"binary preview bypasses line allocation, resets prior cache")
        print("ALL WORKSPACE PERFORMANCE CHECKS PASSED")
    }
    static func legacyStatus(_ repo:String)->[GitFile]{
        let data=Git.read(repo,["status","--porcelain=v1","-z","--untracked-files=all"]).text
        let parts=data.split(separator:"\0",omittingEmptySubsequences:true).map(String.init)
        var cursor=0,out:[GitFile]=[]
        while cursor<parts.count{
            let item=parts[cursor];cursor+=1
            guard item.count>=3 else{continue}
            let code=String(item.prefix(2)),path=String(item.dropFirst(3))
            let renamed=(code.contains("R") || code.contains("C")) && cursor<parts.count
            let old=renamed ? parts[cursor]:nil
            if renamed{cursor+=1}
            out.append(GitFile(code:code,path:path,oldPath:old))
        }
        return out
    }
    // Reference implementation of the old O(lanes²) algorithm; only in tests.
    static func legacyLayout(_ commits:[GraphCommit])->[GraphRow]{
        var active:[GraphLane]=[],rows:[GraphRow]=[],colors=0
        for commit in commits {
            let before=active
            let incoming=before.firstIndex{$0.target==commit.hash}
            let node=incoming ?? before.count
            let nodeColor:Int
            if let incoming{nodeColor=before[incoming].color}else{nodeColor=colors;colors+=1}
            var after=before
            if let incoming{after.remove(at:incoming)}
            var insertion=min(node,after.count)
            for (pIndex,parent) in commit.parents.enumerated() {
                if after.contains(where:{$0.target==parent}){continue}
                let c:Int
                if pIndex==0{c=nodeColor}else{c=colors;colors+=1}
                after.insert(GraphLane(target:parent,color:c),at:insertion);insertion+=1
            }
            var routes:[GraphRoute]=[]
            for (i,lane) in before.enumerated(){
                if lane.target==commit.hash{routes.append(GraphRoute(from:i,to:node,start:0,end:0.5,color:nodeColor))}
                else if let dest=after.firstIndex(where:{$0.target==lane.target}){routes.append(GraphRoute(from:i,to:dest,start:0,end:1,color:lane.color))}
            }
            for parent in commit.parents {
                if let dest=after.firstIndex(where:{$0.target==parent}){routes.append(GraphRoute(from:node,to:dest,start:0.5,end:1,color:after[dest].color))}
            }
            rows.append(GraphRow(commit:commit,node:node,color:nodeColor,routes:routes,before:before,after:after,retainLaneStates:true))
            active=after
        }
        return rows
    }
}
