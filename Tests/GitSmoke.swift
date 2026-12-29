import Foundation
@main struct GitSmoke {
 static func main() throws {
    let fm=FileManager.default
    let base=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("Branchline-tests-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    defer {try? fm.removeItem(at:base)}
    let repo=base.appendingPathComponent("working").path
    let remote=base.appendingPathComponent("remote.git").path
    let other=base.appendingPathComponent("other").path
    let worktree=base.appendingPathComponent("worktree").path
    try fm.createDirectory(atPath:repo,withIntermediateDirectories:true)
    try fm.createDirectory(atPath:remote,withIntermediateDirectories:true)
    func check(_ cond:Bool,_ label:String)throws{if !cond{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
    @discardableResult func g(_ p:String,_ args:[String])throws->String{try Git.checked(p,args)}
    func snapshot()throws->GitSnapshot{try GitSnapshot.load(repo)}
    func write(_ p:String,_ text:String)throws{try text.write(toFile:p,atomically:true,encoding:.utf8)}
    try g(remote,["init","--bare","--initial-branch=main"])
    try g(repo,["init","--initial-branch=main"])
    try g(repo,["config","user.name","Asternod Test"]);try g(repo,["config","user.email","test@example.invalid"]);try g(repo,["config","commit.gpgsign","false"]);try g(repo,["config","core.hooksPath","/dev/null"])
    try write(repo+"/base.txt","start\n");try g(repo,["add","--","base.txt"]);try g(repo,["commit","-m","Initial"]);try g(repo,["remote","add","origin",remote]);try g(repo,["push","--porcelain","--set-upstream","origin","refs/heads/main:refs/heads/main"])
    var s=try snapshot();try check(s.branch=="main" && s.upstream=="origin/main" && !s.dirty,"initial status and upstream")
    try write(repo+"/base.txt","updated\n");try write(repo+"/name with space.txt","new\n")
    s=try snapshot();try check(s.files.count==2 && s.files.contains{$0.path=="name with space.txt" && $0.untracked},"porcelain with spaces")
    try g(repo,["add","--","base.txt"]);s=try snapshot();try check(s.files.contains{$0.path=="base.txt" && $0.staged},"stage file")
    try g(repo,["restore","--staged","--","base.txt"]);s=try snapshot();try check(s.files.contains{$0.path=="base.txt" && !$0.staged && $0.unstaged},"unstage file")
    try g(repo,["stash","push","-u","-m","smoke"]);s=try snapshot();try check(!s.dirty && s.stashes.count==1,"stash includes untracked")
    try g(repo,["stash","apply",s.stashes[0].ref]);s=try snapshot();try check(s.files.count==2 && s.stashes.count==1,"apply preserves stash")
    try g(repo,["add","-A"]);try g(repo,["commit","-m","Local change"]);s=try snapshot();try check(s.ahead==1 && !s.dirty,"commit and ahead")
    try g(repo,["push","--porcelain","origin","refs/heads/main:refs/heads/main"]);s=try snapshot();try check(s.ahead==0,"explicit push")
    try g(repo,["switch","-c","feature"]);try write(repo+"/feat.txt","feature\n");try g(repo,["add","-A"]);try g(repo,["commit","-m","Feature"])
    try g(repo,["switch","--","main"]);try write(repo+"/another.txt","main\n");try g(repo,["add","-A"]);try g(repo,["commit","-m","Main change"]);try g(repo,["switch","--","feature"]);try g(repo,["rebase","--no-autostash","--","main"]);s=try snapshot();try check(s.branch=="feature" && s.operation.isEmpty,"switch/rebase")
    try g(repo,["switch","--","main"]);try g(repo,["merge","--no-edit","--","feature"]);s=try snapshot();try check(!s.dirty && (try GitGraph.load(repo,all:true,limit:120)).rows.contains{$0.commit.subject.contains("Feature")},"merge and graph")
    try g(repo,["worktree","add","-b","parallel",worktree]);s=try snapshot();try check(s.worktrees.contains{$0.path==worktree && $0.branch=="parallel"},"worktree metadata")
    try g(repo,["clone",remote,other]);try g(other,["config","user.name","Other"]);try g(other,["config","user.email","other@example.invalid"]);try g(other,["config","commit.gpgsign","false"]);try g(other,["config","core.hooksPath","/dev/null"]);try write(other+"/remote.txt","remote\n");try g(other,["add","-A"]);try g(other,["commit","-m","Remote commit"]);try g(other,["push","origin","main"]);try g(repo,["fetch","--all","--prune"]);s=try snapshot();try check(s.behind==1 && s.ahead>0,"ahead/behind after fetch");try check(!Git.run(repo,["pull","--ff-only"]).ok,"non-fast-forward pull refuses divergence")
    try g(repo,["rebase","--no-autostash","--","origin/main"]);s=try snapshot();try check(s.behind==0,"rebase remote")
    try g(repo,["switch","-c","conflict"]);try write(repo+"/base.txt","feature conflict\n");try g(repo,["add","-A"]);try g(repo,["commit","-m","Conflict side"]);try g(repo,["switch","--","main"]);try write(repo+"/base.txt","main conflict\n");try g(repo,["add","-A"]);try g(repo,["commit","-m","Conflict main"]);try check(!Git.run(repo,["merge","--no-edit","--","conflict"]).ok,"merge conflict expected");s=try snapshot();try check(s.operation=="merge" && s.conflicts==1,"detect merge operation and conflict");try g(repo,["merge","--abort"]);s=try snapshot();try check(s.operation.isEmpty && !s.dirty,"abort restores clean state")
    try check(Git.topLevel(worktree)==worktree,"worktree detection")
    try check(Git.discover(base.path,depth:2).contains(repo),"scan repos")
    print("ALL TESTS PASSED (isolated local repos only)")
 }
}

