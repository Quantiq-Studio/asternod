import Foundation
@main struct ReviewSmoke{
 static func main()throws{
    let fm=FileManager.default
    let base=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("Asternod-review-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:base)}
    let repo=base.path
    func g(_ a:[String])throws{_ = try Git.checked(repo,a)}
    func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
    func check(_ cond:Bool,_ label:String)throws{if !cond{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
    try g(["init","--initial-branch=main"]);try g(["config","user.name","Asternod test"]);try g(["config","user.email","test@example.invalid"]);try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"])
    try write("modify.txt","first\nsecond\n");try write("delete.txt","remove\n");try write("old name.txt","unchanged rename\n");try g(["add","-A"]);try g(["commit","-m","base"])
    let root=try GitReview.commit(repo,"HEAD")
    try check(root.base==nil && root.files.count==3 && root.files.allSatisfy{$0.kind == .added},"root commit additions without parent")
    try g(["switch","-c","feature"])
    try write("modify.txt","first\nchanged\nthird\n");try fm.removeItem(atPath:repo+"/delete.txt");try fm.moveItem(atPath:repo+"/old name.txt",toPath:repo+"/new name.txt");try write("add.txt","new\n");try Data([0,1,2,255]).write(to:URL(fileURLWithPath:repo+"/binary.dat"))
    try g(["add","-A"]);try g(["commit","-m","feature changes","-m","Explain changes.\n\n- Retain the commit body."])
    let feature=try GitReview.commit(repo,"HEAD")
    try check(feature.files.count==5,"all changed files found")
    try check(feature.messageBody=="Explain changes.\n\n- Retain the commit body." && root.messageBody.isEmpty,"inspector reads complete commit description, optional for root")
    let a=feature.files.first{$0.path=="add.txt"},m=feature.files.first{$0.path=="modify.txt"},d=feature.files.first{$0.path=="delete.txt"},r=feature.files.first{$0.path=="new name.txt"},b=feature.files.first{$0.path=="binary.dat"}
    try check(a?.kind == .added && a?.additions==1 && a?.deletions==0,"added file and line count")
    try check(m?.kind == .modified && m?.additions==2 && m?.deletions==1,"modified file both line counts")
    try check(d?.kind == .deleted && d?.additions==0 && d?.deletions==1,"deleted file and line count")
    try check(r?.kind == .renamed && r?.oldPath=="old name.txt" && r?.additions==0 && r?.deletions==0,"rename path and numstat")
    try check(b?.kind == .added && b?.binary==true && b?.additions==nil,"binary status, no false line count")
    try check(feature.added==3 && feature.deleted==2,"total text line counts")
    let deletedDiff=try GitReview.file(repo,review:feature,file:d!,branch:false)
    try check(deletedDiff.contains("deleted file mode") && deletedDiff.contains("-remove"),"deleted file exact commit patch")
    let renamedDiff=try GitReview.file(repo,review:feature,file:r!,branch:false)
    try check(renamedDiff.contains("rename from old name.txt") && renamedDiff.contains("rename to new name.txt"),"rename patch with both paths")
    try g(["switch","--","main"]);let before=try GitSnapshot.load(repo)
    let branch=try GitReview.branch(repo,GitBranch(name:"feature",remote:false))
    try check(branch.base==before.head && branch.target==feature.target && branch.ahead==1 && branch.behind==0,"branch comparison pinned to two commits")
    try check(branch.files==feature.files,"branch and commit statuses agree for one commit")
    let branchDiff=try GitReview.file(repo,review:branch,file:m!,branch:true)
    try check(branchDiff.contains("-second") && branchDiff.contains("+changed"),"branch diff correct direction")
    let after=try GitSnapshot.load(repo);try check(before.head==after.head && before.branch==after.branch && !after.dirty,"inspection does not switch or mutate")
    let empty=try GitReview.branch(repo,GitBranch(name:"main",remote:false))
    try check(empty.files.isEmpty && empty.ahead==0 && empty.behind==0,"active branch same snapshot")
    try write("other.txt","another\n");try g(["add","-A"]);try g(["commit","-m","main divergence"])
    let divergence=try GitReview.branch(repo,GitBranch(name:"feature",remote:false))
    try check(divergence.ahead==1 && divergence.behind==1 && divergence.files.contains{$0.path=="other.txt" && $0.kind == .deleted},"divergence and target snapshot deletion")
    try g(["merge","--no-edit","--","feature"]);let merge=try GitReview.commit(repo,"HEAD");try check(merge.files==feature.files,"merge review uses first parent")
    let num=ReviewDiff.lines("diff --git a/x b/x\nindex abc..def 100644\n--- a/x\n+++ b/x\n@@ -189,4 +189,5 @@\n context 1\n context 2\n-old\n+new\n+extra\n context 3\n@@ -250,1 +251,1 @@\n-old2\n+new2\n")
    try check(!num.contains{$0.text.hasPrefix("diff --git")} && num.first?.text.hasPrefix("@@")==true,"text diff begins at relevant hunk")
    let contexts=num.filter(\.context)
    try check(contexts.map(\.old)==["189","190","192"] && contexts.map(\.new)==["189","190","193"],"old/new line numbers both advance across context")
    let removed=num.filter(\.deletion),added=num.filter(\.addition)
    try check(removed.map(\.old)==["191","250"] && added.map(\.new)==["191","192","251"],"separate line counters reset correctly across hunks")
    let pairs=ReviewDiff.pairs(num)
    try check(pairs.contains{$0.left?.text=="-old" && $0.right?.text=="+new"} && pairs.contains{$0.left==nil && $0.right?.text=="+extra"},"side-by-side pairs changed lines and leaves blank for extra additions")
    let metadata=ReviewDiff.lines("similarity index 100%\nrename from a\nrename to b\n")
    try check(metadata.contains{$0.text=="rename to b"},"rename-only diff keeps informative metadata")
    print("ALL REVIEW TESTS PASSED")
 }
}

