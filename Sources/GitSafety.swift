import Foundation

struct StashAction:Sendable {
    let stash:GitStash
    let pop:Bool
}
enum GitSafety {
    static func stageArgs(_ file:GitFile)->[String] {
        let paths=[file.path]+((file.code.last == "R") ? (file.oldPath.map{[$0]} ?? []):[])
        return ["--literal-pathspecs","add","-A","--"]+paths
    }
    static func unstageArgs(_ file:GitFile,unborn:Bool)->[String] {
        let paths=[file.path]+((file.code.first == "R") ? (file.oldPath.map{[$0]} ?? []):[])
        return ["--literal-pathspecs"]+(unborn ? ["rm","--cached","--"]:["restore","--staged","--"])+paths
    }
    static func isOID(_ value:String)->Bool {
        (value.count==40 || value.count==64) && value.allSatisfy{ $0.isASCII && $0.isHexDigit }
    }
    static func stashMatches(_ repo:String,_ stash:GitStash)->Bool {
        let current=Git.read(repo,["rev-parse","--verify",stash.ref+"^{commit}"])
        return current.ok && current.trimmed==stash.oid
    }
    static func applyStash(_ repo:String,action:StashAction)throws->GitOutput {
        let stash=action.stash
        guard isOID(stash.oid),stashMatches(repo,stash) else{
            throw GitFailure(message:"La liste des stashes a changé depuis votre sélection. Actualisez et sélectionnez à nouveau le bon stash.")
        }
        let result=Git.run(repo,["stash","apply",stash.oid])
        guard result.ok,action.pop else{return result}
        guard stashMatches(repo,stash) else{
            return GitOutput(status:0,text:result.text+"\nStash appliqué, mais conservé : sa position a changé. Vérifiez la liste avant de le retirer.")
        }
        let drop=Git.run(repo,["stash","drop",stash.ref])
        return GitOutput(status:drop.status,text:result.text+"\n"+drop.text)
    }
}
