import Foundation

@main struct InteractiveRebaseSmoke {
    static func main()throws{
        func check(_ condition:Bool,_ what:String)throws{guard condition else{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        func fixture()throws->String{
            let path="/private/tmp/asternod-interactive-test-"+UUID().uuidString
            try FileManager.default.createDirectory(atPath:path,withIntermediateDirectories:false)
            try run(path,["init","--initial-branch=main"])
            try run(path,["config","user.name","Asternod fixture"]);try run(path,["config","user.email","fixture@example.invalid"]);try run(path,["config","commit.gpgsign","false"]);try run(path,["config","core.hooksPath","/dev/null"])
            try commit(path,file:"shared",contents:"base\n",message:"base")
            return path
        }
        let repo=try fixture();defer{try? FileManager.default.removeItem(atPath:repo)}
        try run(repo,["switch","-c","feature"])
        for name in ["a","b","c","d","e"]{try commit(repo,file:name,contents:name+"\n",message:"commit "+name)}
        let old=try GitSnapshot.load(repo).head
        var plan=try GitInteractiveRebase.load(repo,base:"refs/heads/main")
        try check(plan.entries.count==5 && plan.entries.map(\.subject)==["commit a","commit b","commit c","commit d","commit e"],"load oldest-first exact commit range")
        try check(plan.baseOID==Git.read(repo,["rev-parse","main"]).trimmed,"base pinned")
        var invalid=plan;invalid.entries[0].action = .squash
        try check(invalid.validationError != nil,"cannot squash first")
        invalid=plan;invalid.entries=invalid.entries.map{entry in var e=entry;e.action = .drop;return e}
        try check(invalid.validationError != nil,"cannot drop all")
        invalid=plan;invalid.entries.removeLast();try check(invalid.validationError != nil,"cannot submit missing commit")
        try "dirty\n".write(toFile:repo+"/untracked",atomically:false,encoding:.utf8)
        try expectFailure("dirty state rejects stale plan"){_ = try GitInteractiveRebase.execute(repo,plan:plan)}
        try FileManager.default.removeItem(atPath:repo+"/untracked")
        plan.entries.swapAt(0,1)
        plan.entries[1].action = .squash
        plan.entries[2].action = .fixup
        plan.entries[3].action = .drop
        try check(plan.validationError==nil && plan.resultCount==2 && plan.isReordered,"reorder and combine plan validated")
        try run(repo,["config","rebase.updateRefs","true"]);try run(repo,["config","rebase.rebaseMerges","true"]);try run(repo,["config","rebase.forkPoint","true"])
        let result=try GitInteractiveRebase.execute(repo,plan:plan)
        try check(result.ok,"interactive rebase succeeds: "+result.text)
        let now=try GitSnapshot.load(repo)
        try check(now.head != old && now.branch=="feature" && !now.dirty && now.operation.isEmpty,"rewrite ends clean on original branch")
        let log=Git.read(repo,["log","--format=%s","--reverse","main..HEAD"]).trimmed.components(separatedBy:.newlines)
        try check(log==["commit b","commit e"],"order and squash/fixup produce two commits")
        let body=Git.read(repo,["show","-s","--format=%B","HEAD~1"]).trimmed
        try check(body.contains("commit a") && !body.contains("commit c"),"squash combines messages and fixup discards its message")
        try check(["a","b","c","e"].allSatisfy{FileManager.default.fileExists(atPath:repo+"/"+$0)} && !FileManager.default.fileExists(atPath:repo+"/d"),"drop removes only planned change")
        try check(backupPoints(repo,old),"backup branch exact old head and retained after success")
        try expectFailure("stale HEAD refused"){_ = try GitInteractiveRebase.execute(repo,plan:plan)}
        let stale=try GitInteractiveRebase.load(repo,base:"refs/heads/main")
        let base=Git.read(repo,["rev-parse","main"]).trimmed
        let tree=Git.read(repo,["rev-parse","main^{tree}"]).trimmed
        let revised=Git.run(repo,["commit-tree",tree,"-p",base,"-m","new base"])
        try check(revised.ok,"create a new immutable base commit for stale test")
        try run(repo,["update-ref","refs/heads/main",revised.trimmed,base])
        try expectFailure("stale base refused"){_ = try GitInteractiveRebase.execute(repo,plan:stale)}
        try run(repo,["update-ref","refs/heads/main",base,revised.trimmed])

        let conflict=try fixture();defer{try? FileManager.default.removeItem(atPath:conflict)}
        try run(conflict,["switch","-c","feature"])
        try commit(conflict,file:"shared",contents:"local rewrite\n",message:"local change")
        let conflictHead=try GitSnapshot.load(conflict).head
        try run(conflict,["switch","main"])
        try commit(conflict,file:"shared",contents:"upstream rewrite\n",message:"upstream change")
        try run(conflict,["switch","feature"])
        let conflictPlan=try GitInteractiveRebase.load(conflict,base:"refs/heads/main")
        let interrupted=try GitInteractiveRebase.execute(conflict,plan:conflictPlan)
        let interruptedSnapshot=try GitSnapshot.load(conflict)
        try check(!interrupted.ok && interruptedSnapshot.operation=="rebase" && interruptedSnapshot.conflicts>0,"conflict pauses for normal resolution: "+interrupted.text)
        try check(backupPoints(conflict,conflictHead),"backup survives interrupted rebase")
        try expectFailure("operation already active refuses another rebase"){_ = try GitInteractiveRebase.load(conflict,base:"refs/heads/main")}
        try run(conflict,["rebase","--abort"])
        let aborted=try GitSnapshot.load(conflict)
        try check(aborted.head==conflictHead && aborted.branch=="feature" && aborted.operation.isEmpty && !aborted.dirty,"abort exactly restores original branch, HEAD and worktree")
        try check(backupPoints(conflict,conflictHead),"backup survives abort")
        let merge=try fixture();defer{try? FileManager.default.removeItem(atPath:merge)}
        try run(merge,["switch","-c","feature"])
        try commit(merge,file:"one",contents:"one\n",message:"one")
        try run(merge,["switch","-c","side","main"])
        try commit(merge,file:"two",contents:"two\n",message:"two")
        try run(merge,["switch","feature"]);try run(merge,["merge","--no-ff","--no-edit","side"])
        try expectFailure("merge topology never silently flattened"){_ = try GitInteractiveRebase.load(merge,base:"refs/heads/main")}
        print("ALL INTERACTIVE REBASE CHECKS PASSED")
    }
    static func run(_ repo:String,_ args:[String])throws{
        let r=Git.run(repo,args);guard r.ok else{throw GitFailure(message:r.text)}
    }
    static func commit(_ repo:String,file:String,contents:String,message:String)throws{
        try contents.write(toFile:repo+"/"+file,atomically:false,encoding:.utf8)
        try run(repo,["add","--",file]);try run(repo,["commit","-m",message])
    }
    static func expectFailure(_ name:String,_ block:()throws->Void)throws{
        do{try block()}catch{print("PASS "+name);return}
        throw GitFailure(message:"FAILED: "+name)
    }
    static func backupPoints(_ repo:String,_ head:String)->Bool{
        let refs=Git.read(repo,["for-each-ref","--format=%(objectname)","refs/heads/asternod-backup/"])
        return refs.ok && refs.trimmed.split(whereSeparator:\.isWhitespace).contains{String($0)==head}
    }
}
