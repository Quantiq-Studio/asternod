import Foundation

@main struct ReferenceComparisonSmoke {
    static func main()throws{
        let fm=FileManager.default
        let temp=URL(fileURLWithPath:"/private/tmp",isDirectory:true)
            .appendingPathComponent("Asternod-reference-compare-"+UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer{try? fm.removeItem(at:temp)}
        let repo=temp.path
        @discardableResult func g(_ args:[String])throws->String{
            try Git.checked(repo,args).trimmingCharacters(in:.whitespacesAndNewlines)
        }
        func write(_ name:String,_ text:String)throws{
            try text.write(to:temp.appendingPathComponent(name),atomically:true,encoding:.utf8)
        }
        func check(_ condition:Bool,_ what:String)throws{
            guard condition else{throw GitFailure(message:"FAILED: "+what)}
            print("PASS "+what)
        }
        func rejects(_ work:()throws->Void,_ what:String)throws{
            do{try work()}catch{print("PASS "+what);return}
            throw GitFailure(message:"FAILED: "+what)
        }
        try g(["init","--initial-branch=main"])
        try g(["config","user.name","Reference Fixture"])
        try g(["config","user.email","fixture@example.invalid"])
        try g(["config","commit.gpgsign","false"])
        try g(["config","core.hooksPath","/dev/null"])
        try write("rename-old.txt","same unchanged text\n")
        try write("magic[1].txt","literal base\n")
        try write("magic1.txt","glob collision base\n")
        try write("common.txt","common ancestor\n")
        try g(["add","-A"]);try g(["commit","-m","base"])
        let base=try g(["rev-parse","HEAD"])
        try g(["tag","v0",base])
        try g(["switch","-c","feature"])
        try fm.moveItem(at:temp.appendingPathComponent("rename-old.txt"),to:temp.appendingPathComponent("renamed.txt"))
        try write("magic[1].txt","literal target\n");try write("magic1.txt","glob collision target\n")
        try Data([0,1,2,255,0]).write(to:temp.appendingPathComponent("binary.dat"))
        try g(["add","-A"]);try g(["commit","-m","feature changes"])
        let feature=try g(["rev-parse","HEAD"])
        try g(["tag","-a","v-feature","-m","annotated",feature])
        // A remote-tracking ref is only a local reference; no network or remote is required.
        try g(["update-ref","refs/remotes/fixture/feature",feature])
        try g(["switch","main"])
        try write("main-only.txt","main side\n");try g(["add","-A"]);try g(["commit","-m","main divergence"])
        let main=try g(["rev-parse","HEAD"])
        try g(["tag","main",base]) // deliberately ambiguous short branch and tag
        let blob=try g(["rev-parse","HEAD:common.txt"])
        try g(["tag","blob-only",blob])
        try write("common.txt","staged local\n");try g(["add","common.txt"])
        try write("common.txt","working local\n");try write("untracked.txt","untracked local\n")
        let start=try GitSnapshot.load(repo)
        let refsBefore=try g(["show-ref"])
        let statusBefore=try Git.checked(repo,["status","--porcelain=v1","-z"],read:true)
        let indexURL=temp.appendingPathComponent(".git/index")
        let indexBefore=try Data(contentsOf:indexURL)
        let refs=try ReferenceComparison.loadRefs(repo)
        try check(refs.contains{ $0.kind == .head && $0.revision=="HEAD" } &&
                  refs.contains{ $0.kind == .local && $0.revision=="refs/heads/feature" } &&
                  refs.contains{ $0.kind == .remote && $0.revision=="refs/remotes/fixture/feature" } &&
                  refs.contains{ $0.kind == .tag && $0.revision=="refs/tags/v-feature" },"discover HEAD, branches, remote-tracking refs and tags")
        let pair=try ReferenceComparison.compare(repo,left:"refs/heads/main",right:"refs/tags/v-feature")
        try check(pair.left.hash==main && pair.right.hash==feature && pair.leftOnly==1 && pair.rightOnly==1,"pin commits and count divergence, annotated tag resolves to commit")
        try check(pair.files.count==5 && pair.files.contains{$0.path=="main-only.txt" && $0.kind == .deleted},"compare exact base and target snapshots")
        let rename=pair.files.first{$0.path=="renamed.txt"}
        let binary=pair.files.first{$0.path=="binary.dat"}
        guard let rename,let binary,let literal=pair.files.first(where:{$0.path=="magic[1].txt"}) else{
            throw GitFailure(message:"Fixture lacks expected paths")
        }
        try check(rename.kind == .renamed && rename.oldPath=="rename-old.txt","both rename paths retained")
        let renameDiff=try ReferenceComparison.file(repo,comparison:pair,file:rename)
        try check(renameDiff.contains("rename from rename-old.txt") && renameDiff.contains("rename to renamed.txt"),"exact rename patch")
        try check(binary.binary && binary.kind == .added && binary.additions==nil,"binary recognized with no false line count")
        let binaryPatch=try ReferenceComparison.file(repo,comparison:pair,file:binary)
        try check(binaryPatch.contains("Binary files"),"binary patch identifies nontext differences")
        let literalDiff=try ReferenceComparison.file(repo,comparison:pair,file:literal)
        try check(literalDiff.contains("+literal target") && !literalDiff.contains("glob collision") && !literalDiff.contains("magic1.txt"),"literal pathspec isolates glob-like names")
        let reverse=try ReferenceComparison.reverse(repo,comparison:pair)
        try check(reverse.left.hash==feature && reverse.right.hash==main &&
                  reverse.leftOnly==pair.rightOnly && reverse.rightOnly==pair.leftOnly &&
                  reverse.added==pair.deleted && reverse.deleted==pair.added &&
                  reverse.files.contains{$0.path=="main-only.txt" && $0.kind == .added},"swap reverses counts, direction and statuses")
        let sha=try ReferenceComparison.compare(repo,left:String(base.prefix(12)),right:"fixture/feature")
        try check(sha.left.hash==base && sha.right.hash==feature && sha.leftOnly==0 && sha.rightOnly==1,"abbreviated SHA and exact remote-tracking branch")
        let same=try ReferenceComparison.compare(repo,left:main,right:main)
        try check(same.files.isEmpty && same.leftOnly==0 && same.rightOnly==0,"identical commits produce empty diff and counts")
        try rejects({ _=try ReferenceComparison.compare(repo,left:"main",right:"feature") },"ambiguous branch and tag requires full ref")
        try rejects({ _=try ReferenceComparison.compare(repo,left:"--help",right:"feature") },"option-like input rejected")
        try rejects({ _=try ReferenceComparison.compare(repo,left:"none/such",right:"feature") },"missing reference rejected")
        try rejects({ _=try ReferenceComparison.compare(repo,left:"blob-only",right:"feature") },"non-commit tag rejected")
        try rejects({ _=try ReferenceComparison.file(repo,comparison:pair,file:ReviewFile(status:"A",path:"fake.txt",oldPath:nil)) },"unlisted file rejected")
        // Read-only means the existing staged/working/untracked data and all refs stay untouched.
        let end=try GitSnapshot.load(repo)
        let refsAfter=try g(["show-ref"])
        let statusAfter=try Git.checked(repo,["status","--porcelain=v1","-z"],read:true)
        let indexAfter=try Data(contentsOf:indexURL)
        try check(start.head==end.head && start.branch==end.branch && start.indexSummary==end.indexSummary &&
                  refsBefore==refsAfter && statusBefore==statusAfter && start.files==end.files && indexBefore==indexAfter &&
                  fm.contents(atPath:temp.appendingPathComponent("common.txt").path)==Data("working local\n".utf8),"comparison does not checkout, modify refs, index or files")
        // Moving the symbolic ref after the comparison must not alter later file reads or swap.
        try g(["update-ref","refs/heads/feature",base])
        let oldPair=try ReferenceComparison.compare(repo,left:main,right:feature)
        let pinnedOld=try ReferenceComparison.file(repo,comparison:pair,file:literal)
        let swappedOld=try ReferenceComparison.reverse(repo,comparison:pair)
        try check(oldPair.right.hash==feature && pinnedOld==literalDiff && swappedOld.left.hash==feature,"subsequent ref movement never changes pinned patch or swap")
        try g(["update-ref","refs/heads/feature",feature])
        // Promisor clones can lazy-fetch in an apparently local read.
        try g(["config","remote.fixture.promisor","true"])
        try rejects({ _=try ReferenceComparison.compare(repo,left:base,right:feature) },"partial/promisor clone refused before object reads")
        try g(["config","remote.fixture.promisor","false"])
        let full=try ReferenceComparison.compare(repo,left:base,right:feature)
        try check(full.right.hash==feature,"explicitly disabled promisor not rejected")
        print("ALL REFERENCE COMPARISON CHECKS PASSED")
    }
}
