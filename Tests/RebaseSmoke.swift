import Foundation
@main struct RebaseSmoke {
 static func main() throws {
    let fm=FileManager.default
    let base=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("Branchline-rebase-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    defer {try? fm.removeItem(at:base)}
    let repo=base.path
    func g(_ a:[String])throws{_ = try Git.checked(repo,a)}
    func s()throws->GitSnapshot{try GitSnapshot.load(repo)}
    func check(_ cond:Bool,_ label:String)throws{if !cond{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
    func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
    try g(["init","--initial-branch=main"]);try g(["config","user.name","Test"]);try g(["config","user.email","test@example.invalid"]);try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"]);try write("conflict.txt","base\n");try g(["add","-A"]);try g(["commit","-m","base"])
    try g(["switch","-c","feature"]);try write("conflict.txt","feature\n");try g(["add","-A"]);try g(["commit","-m","feature one"]);try write("second.txt","second\n");try g(["add","-A"]);try g(["commit","-m","feature two"])
    let original=try s()
    try g(["switch","--","main"]);try write("conflict.txt","main\n");try g(["add","-A"]);try g(["commit","-m","main edit"]);try g(["switch","--","feature"])
    try check(!Git.run(repo,["rebase","--no-autostash","--","main"]).ok,"rebase stops on conflict")
    var current=try s();try check(current.operation=="rebase" && current.conflicts==1 && current.files.contains{$0.path=="conflict.txt" && $0.conflict},"rebase conflict detected by snapshot")
    try g(["rebase","--abort"]);current=try s();try check(current.operation.isEmpty && current.branch=="feature" && current.head==original.head && !current.dirty,"abort restores exact original HEAD and clean worktree")
    try check(!Git.run(repo,["rebase","--no-autostash","--","main"]).ok,"repeat rebase conflict")
    try write("conflict.txt","main + feature\n");try g(["add","--","conflict.txt"]);current=try s();try check(current.operation=="rebase" && current.conflicts==0 && current.files.contains(where:\.staged),"resolution staged; continue allowed")
    try g(["rebase","--continue"]);current=try s();try check(current.operation.isEmpty && current.branch=="feature" && !current.dirty && current.head != original.head && fm.fileExists(atPath:repo+"/second.txt"),"continue completes rebase and preserves later commit")
    let content=try String(contentsOfFile:repo+"/conflict.txt",encoding:.utf8);try check(content=="main + feature\n","manual resolution preserved")
    try g(["switch","--","main"]);try write("conflict.txt","other main\n");try g(["add","-A"]);try g(["commit","-m","second main"]);try check(!Git.run(repo,["merge","--no-edit","--","feature"]).ok,"merge conflict stops")
    current=try s();try check(current.operation=="merge" && current.conflicts==1,"merge detected");try write("conflict.txt","both\n");try g(["add","--","conflict.txt"]);try g(["merge","--continue"]);current=try s();try check(current.operation.isEmpty && current.conflicts==0 && !current.dirty,"merge continue completes")
    print("ALL REBASE / CONFLICT TESTS PASSED")
 }
}

