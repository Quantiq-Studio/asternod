import Foundation

struct TimelineEntry:Identifiable,Sendable {
    let id:Int
    let commit:GraphCommit
    let action:String
    let reference:String
}
enum GitTimeline {
    static func reflog(_ repo:String,limit:Int=250)throws->[TimelineEntry] {
        let result=Git.read(repo,["reflog","show","--date=iso-strict","--format=%H%x00%h%x00%s%x00%an%x00%at%x00%gd%x00%gs","-z","-n",String(min(1000,max(1,limit))),"HEAD"])
        if !result.ok {
            if !Git.read(repo,["rev-parse","--verify","HEAD"]).ok{return []}
            throw GitFailure(message:result.trimmed)
        }
        let parts=result.text.components(separatedBy:"\0")
        var output:[TimelineEntry]=[]
        for i in stride(from:0,to:max(0,parts.count-6),by:7) {
            guard GitSafety.isOID(parts[i]),let time=Double(parts[i+4]) else{continue}
            let commit=GraphCommit(hash:parts[i],parents:[],short:parts[i+1],subject:parts[i+2],author:parts[i+3],timestamp:time,refs:[])
            output.append(TimelineEntry(id:i,commit:commit,action:parts[i+6],reference:parts[i+5]))
        }
        return output
    }
    static func file(_ repo:String,path:String,ref:String,limit:Int=250)throws->[TimelineEntry] {
        let oid=Git.read(repo,["rev-parse","--verify","--end-of-options",ref+"^{commit}"])
        guard oid.ok,GitSafety.isOID(oid.trimmed) else{return []}
        let args=["--literal-pathspecs","log","--follow","--decorate=short","--no-color","--format=%H%x1f%P%x1f%h%x1f%s%x1f%an%x1f%at%x1f%D","-z","-n",String(min(1000,max(1,limit))),oid.trimmed,"--",path]
        let result=try Git.checked(repo,args,read:true)
        return GitGraph.parse(result).enumerated().map{TimelineEntry(id:$0.offset,commit:$0.element,action:"",reference:"")}
    }
    static func recoveryName(_ oid:String)->String {
        "rescue/"+String(oid.prefix(10))+"-"+String(UUID().uuidString.lowercased().prefix(6))
    }
}
