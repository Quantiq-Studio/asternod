import Foundation
@main struct PartialSmoke{
 static func main()throws{
    let base=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("Asternod-partial-"+UUID().uuidString)
    let fm=FileManager.default;try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    let repo=base.path, path="file with space.txt"
    func g(_ a:[String])throws{_ = try Git.checked(repo,a)}
    func check(_ cond:Bool,_ label:String)throws{if !cond{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
    func write(_ lines:[String])throws{try (lines.joined(separator:"\n")+"\n").write(toFile:repo+"/"+path,atomically:true,encoding:.utf8)}
    func index()throws->String{try Git.checked(repo,["show",":"+path],read:true)}
    func working()throws->String{try String(contentsOfFile:repo+"/"+path,encoding:.utf8)}
    func req(_ action:PartialAction,_ pick:(PartialPatch)->Set<Int>)throws->GitOutput{let raw=try GitPartial.raw(repo,path:path,staged:action == .unstage);let p=try PartialPatch.parse(raw);let r=try GitPartial.apply(repo,request:PartialRequest(path:path,raw:raw,selected:pick(p),action:action));if !r.ok{FileHandle.standardError.write(Data(r.text.utf8))};return r}
    try g(["init","--initial-branch=main"]);try g(["config","user.name","Asternod test"]);try g(["config","user.email","test@example.invalid"]);try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"])
    let original=(1...28).map{"line \($0)"};try write(original);try g(["add","--",path]);try g(["commit","-m","base"])
    var modified=original;modified[2]="FIRST";modified[19]="SECOND";try write(modified)
    let raw=try GitPartial.raw(repo,path:path,staged:false),p=try PartialPatch.parse(raw)
    try check(p.hunks.count==2 && p.selectable.count==4,"two independent hunks, four changed lines")
    try check(try req(.stage,{$0.hunks[0].selectable}).ok,"stage first hunk")
    var indexText=try index();var workText=try working()
    try check(indexText.contains("FIRST") && !indexText.contains("SECOND") && workText.contains("SECOND"),"only selected hunk staged; both remain in working file")
    try check(try req(.unstage,{$0.selectable}).ok,"unstage chosen hunk")
    indexText=try index();try check(indexText==original.joined(separator:"\n")+"\n","unstage restores index, not worktree")
    try check(try req(.stage,{p in Set(p.hunks[0].lines.filter{$0.kind == .added}.map(\.id))}).ok,"stage addition line alone")
    indexText=try index();try check(indexText.contains("line 3\nFIRST\n") && !indexText.contains("SECOND"),"line selection preserves unselected deletion")
    try check(try req(.unstage,{$0.selectable}).ok,"unstage selected addition")
    indexText=try index();try check(indexText==original.joined(separator:"\n")+"\n","addition unstage exact")
    try check(try req(.stage,{p in Set(p.hunks[1].lines.filter{$0.kind == .removed}.map(\.id))}).ok,"stage isolated deletion from later hunk")
    indexText=try index();try check(!indexText.contains("line 20\n") && !indexText.contains("SECOND") && !indexText.contains("FIRST"),"line deletion only staged; other additions excluded")
    try check(try req(.unstage,{$0.selectable}).ok,"unstage deletion")
    try check(try req(.stage,{$0.hunks[0].selectable}).ok,"stage first hunk before discard test")
    try check(try req(.discard,{$0.selectable}).ok,"discard only remaining worktree hunk")
    indexText=try index();workText=try working()
    try check(indexText==workText && indexText.contains("FIRST") && !workText.contains("SECOND"),"discard retains previously staged change and index")
    try g(["reset","--hard","HEAD"]);try write(modified)
    let stale=try GitPartial.raw(repo,path:path,staged:false),stalePatch=try PartialPatch.parse(stale);var edited=modified;edited[6]="agent changed";try write(edited)
    var rejected=false;do{_ = try GitPartial.apply(repo,request:PartialRequest(path:path,raw:stale,selected:stalePatch.hunks[0].selectable,action:.stage))}catch{rejected=true}
    try check(rejected,"stale diff refuses mutation")
    try g(["reset","--hard","HEAD"]);var insertion=original;insertion.insert("A",at:1);insertion.insert("B",at:19);try write(insertion)
    try check(try req(.stage,{$0.selectable}).ok,"stage all selected across hunks with line shifts")
    indexText=try index();workText=try working();try check(indexText==workText,"multi-hunk line offsets exact")
    try check(try req(.unstage,{p in p.hunks.last!.selectable}).ok,"unstage one shifted hunk")
    indexText=try index();try check(indexText.contains("A\n") && !indexText.contains("B\n") && workText.contains("B\n"),"reverse shifted hunk preserves unrelated staged change")
    var invalid=false;do{_ = try PartialPatch.parse(raw+"\\ No newline at end of file\n")}catch{invalid=true};try check(invalid,"special no-newline diff safely refused")
    for marker in ["… aperçu tronqué","… truncated preview"]{
        var rejected=false;do{_ = try PartialPatch.parse(raw+"\n"+marker)}catch{rejected=true}
        try check(rejected,"partial staging refuses truncated preview in both UI languages")
    }
    print("ALL PARTIAL STAGING TESTS PASSED")
 }
}

