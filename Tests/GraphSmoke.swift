import Foundation
@main struct GraphSmoke{
 static func main()throws{
    func check(_ cond:Bool,_ label:String)throws{if !cond{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
    func c(_ id:String,_ parents:[String])->GraphCommit{GraphCommit(hash:id,parents:parents,short:id,subject:id,author:"test",timestamp:1,refs:[])}
    let sample=[c("merge",["main","feature"]),c("feature",["root"]),c("main",["root"]),c("root",[])]
    let rows=GitGraph.layout(sample)
    try check(rows.count==4 && rows.map(\.id)==sample.map(\.id),"one graph node for each commit")
    try check(rows[0].routes.filter{$0.start==0.5 && $0.end==1}.count==2 && rows[0].after.map(\.target)==["main","feature"],"merge routes to both real parents")
    try check(rows[1].before==rows[0].after && rows[2].before==rows[1].after && rows[3].before==rows[2].after,"lane continuity across consecutive rows")
    try check(rows[1].color != rows[2].color && rows[3].before.count==1 && rows[3].after.isEmpty,"parallel lanes converge once at shared root")
    let octopus=GitGraph.layout([c("M",["A","B","C"]),c("B",["R"]),c("C",["R"]),c("A",["R"]),c("R",[])])
    try check(octopus[0].routes.count==3 && octopus[0].after.count==3 && octopus.last!.after.isEmpty,"three-parent merge and shared root")
    let forks=GitGraph.layout([c("a",["root"]),c("b",["root"]),c("root",[])])
    try check(forks[1].node==1 && forks[1].before.count==1 && forks[1].after.count==1 && forks[1].routes.contains{$0.from==1 && $0.to==0 && $0.start==0.5},"second tip starts independently and connects to active parent")
    let fm=FileManager.default
    let base=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("Asternod-graph-"+UUID().uuidString);try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    let repo=base.path
    func g(_ a:[String])throws{_ = try Git.checked(repo,a)}
    func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
    try g(["init","--initial-branch=main"]);try g(["config","user.name","Test Graph"]);try g(["config","user.email","graph@example.invalid"]);try g(["config","commit.gpgsign","false"]);try g(["config","core.hooksPath","/dev/null"]);try write("base.txt","base\n");try g(["add","-A"]);try g(["commit","-m","base"])
    try g(["switch","-c","feature"]);try write("feat.txt","feature\n");try g(["add","-A"]);try g(["commit","-m","feature"])
    try g(["switch","--","main"]);try write("main.txt","main\n");try g(["add","-A"]);try g(["commit","-m","main"]);try g(["merge","--no-ff","--no-edit","--","feature"]);try g(["tag","v1"])
    try g(["branch","side","HEAD^1"]);try g(["switch","--","side"]);try write("side.txt","side\n");try g(["add","-A"]);try g(["commit","-m","side only"]);try g(["switch","--","main"])
    let all=try GitGraph.load(repo,all:true,limit:10,retainLaneStates:true),active=try GitGraph.load(repo,all:false,limit:10)
    try check(all.rows.count==5 && active.rows.count==4 && all.rows.contains{$0.commit.subject=="side only"} && !active.rows.contains{$0.commit.subject=="side only"},"scope all versus active branch")
    try check(active.rows.first!.commit.isMerge && active.rows.first!.commit.refs.contains("tag: v1") && active.rows.first!.commit.head,"real merge parents/tag/HEAD parsed")
    try check(active.rows.allSatisfy{$0.commit.hash.count==40 && $0.commit.author=="Test Graph"},"metadata and full SHA")
    let limited=try GitGraph.load(repo,all:true,limit:2)
    try check(limited.rows.count==2 && limited.hasMore,"pagination detects further commits")
    try check(!all.hasMore && all.rows.last!.after.isEmpty,"full graph terminates")
    let oldTip=all.rows.last!.id
    let deep=try GitGraph.focus(repo,target:oldTip,all:true,currentLimit:2,pageSize:2)
    try check(deep.scopedTip==nil && deep.graph.rows.contains{$0.id==oldTip} && deep.limit>=5,"jump expands global graph beyond first page")
    let sideTip=all.rows.first{$0.commit.subject=="side only"}!.id
    let excluded=try GitGraph.focus(repo,target:sideTip,all:false,currentLimit:2,pageSize:2)
    try check(excluded.scopedTip==sideTip && excluded.graph.rows.first?.id==sideTip,"active-branch scope falls back to selected ancestry")
    let beyond=try GitGraph.focus(repo,target:oldTip,all:true,currentLimit:1,pageSize:2,maxHistory:1)
    try check(beyond.scopedTip==oldTip && beyond.graph.rows.first?.id==oldTip,"bounded graph falls back for older tip without unbounded history")
    try g(["update-ref","refs/remotes/origin/old",oldTip])
    let remote=try GitReview.branchTip(repo,GitBranch(name:"origin/old",remote:true))
    try check(remote.hash==oldTip,"remote ref tip uses full remote namespace")
    let retained=try GitGraph.load(repo,all:true,limit:2,scopedTip:sideTip)
    try check(retained.rows.first?.id==sideTip && retained.rows.allSatisfy{$0.id != active.rows.first?.id},"focused pagination stays anchored to the pinned tip")
    let st=try GitSnapshot.load(repo);try check(st.branch=="main" && !st.dirty,"graph did not mutate repository")
    print("ALL GRAPH TESTS PASSED")
 }
}

