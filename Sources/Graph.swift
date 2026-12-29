import Foundation

struct GraphCommit:Identifiable,Hashable,Sendable {
    let hash:String;let parents:[String];let short:String;let subject:String;let author:String;let timestamp:Double;let refs:[String]
    var id:String{hash}
    var isMerge:Bool{parents.count>1}
    var head:Bool{refs.contains{$0=="HEAD" || $0.hasPrefix("HEAD -> ")}}
}
struct GraphLane:Equatable,Sendable {let target:String;let color:Int}
struct GraphRoute:Equatable,Sendable {
    let from:Int;let to:Int;let start:Double;let end:Double;let color:Int
}
struct GraphRow:Identifiable,Sendable {
    let commit:GraphCommit;let node:Int;let color:Int;let routes:[GraphRoute];let before:[GraphLane];let after:[GraphLane]
    var id:String{commit.id}
    var columns:Int{max(node+1,max(before.count,after.count))}
}
struct GraphResult:Sendable {
    let rows:[GraphRow];let hasMore:Bool
    var columns:Int{max(1,rows.map(\.columns).max() ?? 1)}
}
enum GitGraph {
    static func parse(_ raw:String)->[GraphCommit]{
        let records=raw.split(separator:"\0",omittingEmptySubsequences:true)
        return records.compactMap{record in
            let p=record.split(separator:"\u{1F}",maxSplits:6,omittingEmptySubsequences:false).map(String.init)
            guard p.count==7 else{return nil}
            let hash=p[0].trimmingCharacters(in:.whitespacesAndNewlines)
            guard (hash.count==40 || hash.count==64),hash.allSatisfy(\.isHexDigit),let date=Double(p[5]) else{return nil}
            return GraphCommit(hash:hash,parents:p[1].split(separator:" ").map(String.init),short:p[2],subject:p[3],author:p[4],timestamp:date,refs:p[6].split(separator:",").map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty})
        }
    }
    static func layout(_ commits:[GraphCommit])->[GraphRow]{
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
                after.insert(GraphLane(target:parent,color:c),at:insertion)
                insertion+=1
            }
            var routes:[GraphRoute]=[]
            for (i,lane) in before.enumerated(){
                if lane.target==commit.hash{routes.append(GraphRoute(from:i,to:node,start:0,end:0.5,color:nodeColor))}
                else if let dest=after.firstIndex(where:{$0.target==lane.target}){routes.append(GraphRoute(from:i,to:dest,start:0,end:1,color:lane.color))}
            }
            for parent in commit.parents {
                if let dest=after.firstIndex(where:{$0.target==parent}){routes.append(GraphRoute(from:node,to:dest,start:0.5,end:1,color:after[dest].color))}
            }
            rows.append(GraphRow(commit:commit,node:node,color:nodeColor,routes:routes,before:before,after:after))
            active=after
        }
        return rows
    }
    static func load(_ repo:String,all:Bool,limit:Int)throws->GraphResult{
        let count=min(5000,max(1,limit))
        var args=["log","--topo-order","--decorate=short","--no-color","--format=%H%x1f%P%x1f%h%x1f%s%x1f%an%x1f%at%x1f%D","-z","-n",String(count+1)]
        args += all ? ["--all","HEAD"] : ["HEAD"]
        let result=Git.read(repo,args)
        if !result.ok {
            let head=Git.read(repo,["rev-parse","--verify","HEAD"])
            if !head.ok{return GraphResult(rows:[],hasMore:false)}
            throw GitFailure(message:result.trimmed)
        }
        let commits=parse(result.text)
        if commits.isEmpty && !result.text.isEmpty{throw GitFailure(message:"Le graphe n'a pas pu être interprété.")}
        return GraphResult(rows:layout(Array(commits.prefix(count))),hasMore:commits.count>count)
    }
}

