import Foundation
@main struct DiscardSmoke{
 static func main()throws{
    let fm=FileManager.default,base=URL(fileURLWithPath:"/private/tmp").appendingPathComponent("Asternod-discard-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    let repo=base.path
    func g(_ a:[String])throws{_ = try Git.checked(repo,a)}
    func w(_ path:String,_ text:String)throws{try text.write(to:base.appendingPathComponent(path),atomically:true,encoding:.utf8)}
    func r(_ path:String)throws->String{try String(contentsOf:base.appendingPathComponent(path),encoding:.utf8)}
    func check(_ cond:Bool,_ text:String)throws{guard cond else{throw GitFailure(message:"FAIL "+text)};print("PASS "+text)}
    func req(_ path:String,_ mode:DiscardMode)throws->DiscardRequest{let s=try GitSnapshot.load(repo);guard let f=s.files.first(where:{$0.path==path}) else{throw GitFailure(message:"Missing "+path)};return try GitDiscard.prepare(repo,file:f,mode:mode,snapshot:s)}
    func restore(_ path:String,_ mode:DiscardMode)throws->GitOutput{try GitDiscard.apply(repo,request:req(path,mode))}
    try g(["init","--initial-branch=main"]);try g(["config","user.name","Test"]);try g(["config","user.email","test@example.invalid"]);try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"])
    try w("file.txt","base");try w("other.txt","other");try w("literal[1].txt","literal");try w("literal1.txt","not literal");try g(["add","-A"]);try g(["commit","-m","base"])
    try w("file.txt","staged");try g(["add","file.txt"]);try w("file.txt","working");try w("other.txt","other change")
    try check(try restore("file.txt",.working).ok,"working restore succeeds")
    try check(try r("file.txt")=="staged" && r("other.txt")=="other change","working restore preserves index and unrelated file")
    try w("file.txt","new working");try check(try restore("file.txt",.all).ok,"staged and working restore succeeds")
    try check(try r("file.txt")=="base" && Git.read(repo,["diff","--cached","--","file.txt"]).text.isEmpty,"file restored to HEAD only")
    try fm.removeItem(at:base.appendingPathComponent("file.txt"))
    try check(try restore("file.txt",.working).ok && r("file.txt")=="base","deleted tracked file restored")
    try w("literal[1].txt","changed");try w("literal1.txt","other changed")
    try check(try restore("literal[1].txt",.working).ok && r("literal1.txt")=="other changed","literal pathspec preserves similarly named file")
    let bin=base.appendingPathComponent(".DS_Store");try Data([0,2,255,1]).write(to:bin)
    let trash=base.appendingPathComponent("fakeTrash");try fm.createDirectory(at:trash,withIntermediateDirectories:true)
    let moved=try GitDiscard.apply(repo,request:req(".DS_Store",.working),trash:{url in try fm.moveItem(at:url,to:trash.appendingPathComponent(url.lastPathComponent))})
    try check(moved.ok && !fm.fileExists(atPath:bin.path) && Data(contentsOf:trash.appendingPathComponent(".DS_Store"))==Data([0,2,255,1]),"untracked binary moved without Git staging")
    try w("file.txt","old");let stale=try req("file.txt",.working);try w("file.txt","agent changed")
    var rejects=false;do{_ = try GitDiscard.apply(repo,request:stale)}catch{rejects=true}
    try check(rejects && r("file.txt")=="agent changed","stale working content protected")
    try w("new.txt","new");try g(["add","new.txt"]);try check(try restore("new.txt",.all).ok && !fm.fileExists(atPath:base.appendingPathComponent("new.txt").path),"staged new file discard")
    let untracked=base.appendingPathComponent("link");try fm.createSymbolicLink(at:untracked,withDestinationURL:base.appendingPathComponent("other.txt"))
    rejects=false;do{_ = try req("link",.working)}catch{rejects=true};try check(rejects && r("other.txt")=="other change","symlink not followed")
    rejects=false;do{_ = try GitDiscard.safeURL(repo,"../outside")}catch{rejects=true};try check(rejects,"traversal rejected")
    print("ALL DISCARD TESTS PASSED")
 }
}

