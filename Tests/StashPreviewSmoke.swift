import Foundation

@main struct StashPreviewSmoke {
    static func main()throws{
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("Asternod-stash-preview-"+UUID().uuidString)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:folder)}
        let repo=folder.resolvingSymlinksInPath().path
        @discardableResult func g(_ a:[String])throws->String{try Git.checked(repo,a)}
        func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
        func check(_ cond:Bool,_ what:String)throws{guard cond else{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        func snap()throws->GitSnapshot{try GitSnapshot.load(repo)}
        func entry(_ result:StashPreviewResult,_ scope:StashScope,_ path:String)throws->StashPreviewFile{
            guard let file=result.files.first(where:{$0.scope==scope && $0.file.path==path}) else{throw GitFailure(message:"FAILED: missing \(scope.rawValue) \(path)")}
            return file
        }

        try g(["init","--initial-branch=main"])
        try g(["config","user.name","Fixture"]);try g(["config","user.email","fixture@example.invalid"])
        try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"])
        try write("a[1].txt","original literal\n")
        try write("a1.txt","original sibling\n")
        try write("old name.txt","Rename this uniquely named content.\n")
        try write("delete.txt","Delete tracked data.\n")
        try g(["add","-A"]);try g(["commit","-m","Initial files"])
        let base=try snap().head
        try write("a[1].txt","staged literal\n")
        try g(["--literal-pathspecs","add","--","a[1].txt"])
        try g(["mv","old name.txt","new [name].txt"])
        try g(["rm","--","delete.txt"])
        try write("a[1].txt","working literal\n");try write("a1.txt","working sibling\n")
        try write("new [2].txt","untracked literal\n")
        try write("new 2.txt","untracked sibling\n")
        try Data([0,1,2,255,0,9]).write(to:folder.appendingPathComponent("binary.dat"))
        try write("huge.txt",String(repeating:"x",count:GitStashPreview.blobLimit+1))
        try g(["stash","push","-u","-m","Mixed preview"])
        let before=try snap()
        guard let stash=before.stashes.first else{throw GitFailure(message:"FAILED: stash fixture absent")}
        let result=try GitStashPreview.load(repo,stash:stash)
        try check(result.base==base && result.worktree==stash.oid && result.untracked != nil,"stash parents and immutable OID pinned")
        try check(result.sections.map(\.scope)==[.staged,.unstaged,.untracked],"three distinct recorded states")
        try check(result.files.filter{$0.scope == .staged}.count==3 && result.files.filter{$0.scope == .unstaged}.count==2 && result.files.filter{$0.scope == .untracked}.count==4,"staged, unstaged and untracked counts match")
        let indexed=try entry(result,.staged,"a[1].txt")
        let working=try entry(result,.unstaged,"a[1].txt")
        try check(indexed.id != working.id && result.uniqueFileCount==8,"same file in multiple states has distinct IDs")
        let a=try GitStashPreview.patch(result,file:indexed),b=try GitStashPreview.patch(result,file:working)
        try check(a.text.contains("-original literal") && a.text.contains("+staged literal") && !a.text.contains("working literal"),"staged patch compares base to saved index")
        try check(b.text.contains("-staged literal") && b.text.contains("+working literal") && !b.text.contains("working sibling"),"working patch compares saved index to saved worktree, literal path only")
        let renamed=try entry(result,.staged,"new [name].txt")
        let renamePatch=try GitStashPreview.patch(result,file:renamed)
        try check(renamed.file.kind == .renamed && renamed.file.oldPath=="old name.txt" && renamePatch.text.contains("rename from old name.txt") && renamePatch.text.contains("rename to new [name].txt"),"rename preview contains both original and target paths")
        let deleted=try entry(result,.staged,"delete.txt")
        let deletePatch=try GitStashPreview.patch(result,file:deleted)
        try check(deleted.file.kind == .deleted && deletePatch.text.contains("-Delete tracked data."),"staged deletion is previewed")
        let untracked=try entry(result,.untracked,"new [2].txt")
        let untrackedPatch=try GitStashPreview.patch(result,file:untracked)
        try check(untracked.file.kind == .added && untrackedPatch.text.contains("+untracked literal") && !untrackedPatch.text.contains("untracked sibling"),"untracked parent preview includes only exact path")
        let binary=try entry(result,.untracked,"binary.dat")
        let binaryPatch=try GitStashPreview.patch(result,file:binary)
        try check(binary.file.binary && binaryPatch.text.contains("Binary files"),"binary metadata without raw binary content")
        let huge=try entry(result,.untracked,"huge.txt")
        let hugePatch=try GitStashPreview.patch(result,file:huge)
        try check(hugePatch.unavailableReason != nil && hugePatch.text.isEmpty,"oversized one-line blob does not produce a giant patch")
        let after=try snap()
        try check(before.head==after.head && before.indexSummary==after.indexSummary && before.files==after.files && before.stashes.map(\.oid)==after.stashes.map(\.oid),"preview leaves HEAD, index, worktree and stash list unchanged")
        try write("a1.txt","subsequent change\n");try g(["stash","push","-m","New top"])
        var rejected=false
        do{_ = try GitStashPreview.load(repo,stash:stash)}catch{rejected=true}
        try check(rejected,"stale stash selector is refused when opening preview")
        let oldPatch=try GitStashPreview.patch(result,file:working)
        try check(oldPatch.text==b.text,"open preview still reads the original pinned object despite selector renumbering")
        rejected=false
        do{_ = try GitSafety.applyStash(repo,action:StashAction(stash:stash,pop:true))}catch{rejected=true}
        let stale=try snap()
        try check(rejected && !stale.dirty && stale.stashes.count==2,"stale apply/pop refuses mutation")
        let ordinary=try GitStashPreview.load(repo,stash:stale.stashes[0])
        try check(ordinary.untracked==nil && ordinary.sections.count==2 && ordinary.sections[0].files.isEmpty && ordinary.sections[1].files.count==1,"ordinary stash with no third parent has no invented untracked changes")
        try write("only new.txt","only untracked\n");try g(["stash","push","-u","-m","Only untracked"])
        let latest=try snap()
        let only=try GitStashPreview.load(repo,stash:latest.stashes[0])
        try check(only.sections[0].files.isEmpty && only.sections[1].files.isEmpty && only.sections[2].files.count==1,"untracked-only stash has empty tracked states")
        print("ALL STASH PREVIEW CHECKS PASSED")
    }
}
