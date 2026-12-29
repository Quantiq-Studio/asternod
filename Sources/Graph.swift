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
    let columns:Int
    var id:String{commit.id}
    init(commit:GraphCommit,node:Int,color:Int,routes:[GraphRoute],before:[GraphLane],after:[GraphLane],retainLaneStates:Bool){
        self.commit=commit;self.node=node;self.color=color;self.routes=routes
        self.columns=max(node+1,max(before.count,after.count))
        // Lane identities are useful for topology unit tests but the UI only
        // draws routes, node and width. Avoid retaining one lane array per row
        // in a paged production graph (especially hundreds of active branches).
        self.before=retainLaneStates ? before:[];self.after=retainLaneStates ? after:[]
    }
}
struct GraphResult:Sendable {
    let rows:[GraphRow];let hasMore:Bool
    let columns:Int
    init(rows:[GraphRow],hasMore:Bool){
        self.rows=rows;self.hasMore=hasMore
        self.columns=rows.reduce(1){max($0,$1.columns)}
    }
}
struct GraphFocusResult:Sendable {
    let graph:GraphResult
    let limit:Int
    /// Non-nil only when the target is beyond the configured bounded history.
    let scopedTip:String?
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
    static func layout(_ commits:[GraphCommit],retainLaneStates:Bool=true)->[GraphRow]{
        var active:[GraphLane]=[],rows:[GraphRow]=[],colors=0
        rows.reserveCapacity(commits.count)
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
            // Wide histories used to linearly scan the full lane array for
            // every route, quadratic in active branches. Index it once per
            // row when wide; small histories retain the cheap array search.
            let indexed:[String:Int]?=after.count>=12 ? Dictionary(uniqueKeysWithValues:after.enumerated().map{($0.element.target,$0.offset)}):nil
            func destination(_ target:String)->Int?{
                if let indexed{return indexed[target]}
                return after.firstIndex{$0.target==target}
            }
            var routes:[GraphRoute]=[]
            routes.reserveCapacity(before.count+commit.parents.count)
            for (i,lane) in before.enumerated(){
                if lane.target==commit.hash{routes.append(GraphRoute(from:i,to:node,start:0,end:0.5,color:nodeColor))}
                else if let dest=destination(lane.target){routes.append(GraphRoute(from:i,to:dest,start:0,end:1,color:lane.color))}
            }
            for parent in commit.parents {
                if let dest=destination(parent){routes.append(GraphRoute(from:node,to:dest,start:0.5,end:1,color:after[dest].color))}
            }
            rows.append(GraphRow(commit:commit,node:node,color:nodeColor,routes:routes,before:before,after:after,retainLaneStates:retainLaneStates))
            active=after
        }
        return rows
    }
    private static func validHash(_ id:String)->Bool{(id.count==40 || id.count==64) && id.allSatisfy(\.isHexDigit)}
    /// Locate the selected tip with a bounded hash-only walk. Lay out only
    /// enough history to show it, or use its ancestry beyond the scope/cap.
    static func focus(_ repo:String,target:String,all:Bool,currentLimit:Int,pageSize:Int,maxHistory:Int=5000)throws->GraphFocusResult{
        guard validHash(target) else{throw GitFailure(message:L10n.text("Identifiant Git invalide.", "Invalid Git ID."))}
        let cap=min(5000,max(1,maxHistory)),page=min(5000,max(1,pageSize))
        var args=["rev-list","--topo-order","--max-count=\(cap)"]
        args += all ? ["--all","HEAD"]:["HEAD"]
        let ids=try Git.checked(repo,args,read:true).split(whereSeparator:{$0.isWhitespace})
        if let index=ids.firstIndex(where:{String($0)==target}){
            let limit=min(cap,max(currentLimit,((index+page)/page)*page))
            let graph=try load(repo,all:all,limit:limit)
            // References may have moved between the index and graph reads.
            if graph.rows.contains(where:{$0.id==target}){return GraphFocusResult(graph:graph,limit:limit,scopedTip:nil)}
        }
        let graph=try load(repo,all:all,limit:page,scopedTip:target)
        guard graph.rows.first?.id==target else{throw GitFailure(message:L10n.text("Dernier commit introuvable dans le graphe.", "Last commit not found in the graph."))}
        return GraphFocusResult(graph:graph,limit:page,scopedTip:target)
    }
    static func load(_ repo:String,all:Bool,limit:Int,retainLaneStates:Bool=false,scopedTip:String?=nil)throws->GraphResult{
        let count=min(5000,max(1,limit))
        var args=["log","--topo-order","--decorate=short","--no-color","--format=%H%x1f%P%x1f%h%x1f%s%x1f%an%x1f%at%x1f%D","-z","-n",String(count+1)]
        if let scopedTip {
            guard validHash(scopedTip) else{throw GitFailure(message:L10n.text("Identifiant Git invalide.", "Invalid Git ID."))}
            args += [scopedTip,"--"]
        }else{args += all ? ["--all","HEAD"] : ["HEAD"]}
        let result=Git.read(repo,args)
        if !result.ok {
            let head=Git.read(repo,["rev-parse","--verify","HEAD"])
            if !head.ok{return GraphResult(rows:[],hasMore:false)}
            throw GitFailure(message:result.trimmed)
        }
        let commits=parse(result.text)
        if commits.isEmpty && !result.text.isEmpty{throw GitFailure(message:"Le graphe n'a pas pu être interprété.")}
        return GraphResult(rows:layout(Array(commits.prefix(count)),retainLaneStates:retainLaneStates),hasMore:commits.count>count)
    }
}

