import Foundation

struct GitOutput: Sendable { let status: Int32; let text: String
    var ok: Bool { status == 0 }
    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
struct GitFailure: LocalizedError { let message: String; var errorDescription: String? { L10n.diagnostic(message) } }
private final class OutputBox: @unchecked Sendable {var data=Data()}
enum Git {
    static func run(_ repo: String, _ args: [String], read: Bool = false, executable:String?=nil) -> GitOutput {
        let p = Process()
        guard let binary=executable ?? GitInstallation.resolve() else{return GitOutput(status:-1,text:"Git est introuvable. Ouvrez Réglages → Git pour le détecter ou l’installer.")}
        p.executableURL = URL(fileURLWithPath:binary)
        // Do not inherit a protected or deleted launch directory. Git enters the
        // explicitly selected repository using -C, so a denied repo still fails safely.
        p.currentDirectoryURL = URL(fileURLWithPath:"/",isDirectory:true)
        p.arguments = ["-C", repo, "-c", "core.quotepath=false"] + (read ? ["--no-optional-locks"] : []) + args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_PAGER"] = "cat"
        env["GIT_EDITOR"] = "true"
        env["GIT_SEQUENCE_EDITOR"] = "true"
        env["LC_ALL"] = "C"
        for key in ["GIT_DIR","GIT_WORK_TREE","GIT_INDEX_FILE","GIT_COMMON_DIR","GIT_OBJECT_DIRECTORY","GIT_ALTERNATE_OBJECT_DIRECTORIES","GIT_NAMESPACE"] {env.removeValue(forKey:key)}
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe();let errors = Pipe()
        p.standardOutput = pipe; p.standardError = errors
        do {
            try p.run()
            let err = OutputBox();let group=DispatchGroup();group.enter()
            DispatchQueue.global(qos:.utility).async {err.data=errors.fileHandleForReading.readDataToEndOfFile();group.leave()}
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit();group.wait()
            let output=String(decoding:data,as:UTF8.self)
            let diagnostics=String(decoding:err.data,as:UTF8.self)
            return GitOutput(status:p.terminationStatus,text:read && p.terminationStatus == 0 ? output : output+diagnostics)
        } catch { return GitOutput(status: -1, text: error.localizedDescription) }
    }
    static func read(_ repo: String, _ args: [String]) -> GitOutput { run(repo,args,read:true) }
    static func checked(_ repo: String, _ args: [String], read: Bool = false) throws -> String {
        let r = run(repo,args,read:read)
        guard r.ok else { throw GitFailure(message:r.trimmed.isEmpty ? "Git: commande échouée (\(r.status))." : r.trimmed) }
        return r.text
    }
    static func topLevel(_ path: String) -> String? {
        let r = read(path, ["rev-parse","--show-toplevel"])
        return r.ok && !r.trimmed.isEmpty ? r.trimmed : nil
    }
    static func discover(_ folder:String, depth:Int = 2) -> [String] {
        let fm = FileManager.default
        var found = Set<String>()
        func visit(_ url: URL,_ level:Int) {
            if fm.fileExists(atPath:url.appendingPathComponent(".git").path) {
                if let root = topLevel(url.path) { found.insert(root) }
                return
            }
            guard level > 0 else { return }
            let children = (try? fm.contentsOfDirectory(at:url,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles,.skipsPackageDescendants])) ?? []
            for child in children {
                guard let values = try? child.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]), values.isDirectory == true, values.isSymbolicLink != true else { continue }
                if ["node_modules","build","vendor","Pods","DerivedData"].contains(child.lastPathComponent) { continue }
                visit(child,level-1)
            }
        }
        visit(URL(fileURLWithPath:folder),depth)
        return found.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
struct GitFile: Identifiable, Hashable, Sendable {
    let code:String; let path:String; let oldPath:String?
    var id:String { path }
    var staged:Bool { let x = code.first ?? " "; return x != " " && x != "?" && x != "!" && !conflict }
    var unstaged:Bool { let y = code.last ?? " "; return y != " " && y != "!" }
    var untracked:Bool { code == "??" }
    var conflict:Bool { ["DD","AU","UD","UA","DU","AA","UU"].contains(code) }
}
struct GitBranch: Identifiable, Hashable, Sendable { let name:String; let remote:Bool; var id:String {name} }
struct GitStash: Identifiable, Hashable, Sendable { let ref:String; let message:String; let oid:String; var id:String{ref} }
struct GitWorktree: Identifiable, Hashable, Sendable { let path:String; let branch:String; var id:String{path} }
struct GitSnapshot: Equatable, Sendable {
    var branch = "HEAD"; var upstream = ""; var ahead=0; var behind=0
    var files:[GitFile]=[]; var branches:[GitBranch]=[]; var stashes:[GitStash]=[]
    var worktrees:[GitWorktree]=[]; var remotes:[String]=[]
    var remote = ""; var mergeRef = ""; var operation = ""; var graphRevision=""
    var head = ""; var fetchedHead = ""; var indexSummary = ""; var workingNumstat = ""; var stagedNumstat = ""
    var dirty:Bool { !files.isEmpty }
    var conflicts:Int { files.filter(\.conflict).count }

    // Porcelain v2 returns the complete worktree status and immutable branch
    // metadata in one process. Its NUL-delimited paths are not shell-quoted.
    static func parseStatus(_ raw:String)->GitSnapshot{
        var s=GitSnapshot()
        let parts=raw.split(separator:"\0",omittingEmptySubsequences:true)
        var i=0
        while i<parts.count{
            let record=parts[i];i+=1
            if record.hasPrefix("# branch.oid "){
                let value=String(record.dropFirst(13));s.head=value=="(initial)" ? "":value
            }else if record.hasPrefix("# branch.head "){
                let value=String(record.dropFirst(14));s.branch=value=="(detached)" ? "HEAD détachée":value
            }else if record.hasPrefix("# branch.upstream "){
                s.upstream=String(record.dropFirst(18))
            }else if record.hasPrefix("# branch.ab "){
                let values=record.dropFirst(12).split(separator:" ")
                if values.count==2{s.ahead=Int(values[0].dropFirst()) ?? 0;s.behind=Int(values[1].dropFirst()) ?? 0}
            }else if record.hasPrefix("? "){
                s.files.append(GitFile(code:"??",path:String(record.dropFirst(2)),oldPath:nil))
            }else if record.hasPrefix("1 ") || record.hasPrefix("2 ") || record.hasPrefix("u "){
                let isRename=record.hasPrefix("2 ")
                let splits=record.hasPrefix("u ") ? 10:isRename ? 9:8
                let fields=record.split(separator:" ",maxSplits:splits,omittingEmptySubsequences:false)
                // A rename's old path is a separate NUL record. Consume it
                // even if the primary record is malformed, never as status.
                let old=isRename && i<parts.count ? String(parts[i]):nil
                if isRename && i<parts.count{i+=1}
                guard fields.count==splits+1,fields[1].count==2 else{continue}
                let code=String(fields[1]).replacingOccurrences(of:".",with:" ")
                s.files.append(GitFile(code:code,path:String(fields.last!),oldPath:old))
            }
        }
        return s
    }
    // Repo-picker summaries only count records. Avoid materializing a
    // GitFile and pathname strings for every file of every background repo.
    static func parseSummary(_ raw:String)->(branch:String,changes:Int,ahead:Int,behind:Int){
        var branch="",changes=0,ahead=0,behind=0,skipOldPath=false
        for record in raw.split(separator:"\0",omittingEmptySubsequences:true){
            if skipOldPath{skipOldPath=false;continue}
            if record.hasPrefix("# branch.head "){
                let value=String(record.dropFirst(14));branch=value=="(detached)" ? "HEAD détachée":value
            }else if record.hasPrefix("# branch.ab "){
                let values=record.dropFirst(12).split(separator:" ")
                if values.count==2{ahead=Int(values[0].dropFirst()) ?? 0;behind=Int(values[1].dropFirst()) ?? 0}
            }else if record.hasPrefix("2 "){changes+=1;skipOldPath=true}
            else if record.hasPrefix("1 ") || record.hasPrefix("u ") || record.hasPrefix("? "){changes+=1}
        }
        return(branch,changes,ahead,behind)
    }
    static func load(_ repo:String) throws -> GitSnapshot {
        var s=parseStatus(try Git.checked(repo,["status","--porcelain=v2","--branch","--ahead-behind","-z","--untracked-files=all"],read:true))
        // The raw index fingerprint is intentionally always read: it remains a
        // safety guard against an external Git tool changing index contents.
        s.indexSummary=Git.read(repo,["diff","--cached","--raw","--no-abbrev","-z","--no-ext-diff"]).text
        // Numstat is visual metadata. Don't start two more Git subprocesses
        // for an empty index or a working tree with only untracked paths.
        if s.files.contains(where:{(!$0.untracked && $0.unstaged) || $0.conflict}){
            s.workingNumstat=Git.read(repo,["diff","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text
        }
        if !s.indexSummary.isEmpty || s.files.contains(where:{$0.staged || $0.conflict}){
            s.stagedNumstat=Git.read(repo,["diff","--cached","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text
        }
        // One configuration lookup preserves push settings even for a missing
        // upstream; exact subsection names avoid regexp injection.
        let branchConfig=Git.read(repo,["config","--null","--get-regexp","^branch\\..*\\.(remote|merge)$"])
        let configPrefix="branch."+s.branch+"."
        if branchConfig.ok{
            for record in branchConfig.text.split(separator:"\0"){
                let pair=record.split(separator:"\n",maxSplits:1,omittingEmptySubsequences:false)
                guard pair.count==2 else{continue}
                if pair[0]==configPrefix+"remote"{s.remote=String(pair[1]).trimmingCharacters(in:.whitespacesAndNewlines)}
                if pair[0]==configPrefix+"merge"{s.mergeRef=String(pair[1]).trimmingCharacters(in:.whitespacesAndNewlines)}
            }
        }
        s.remotes=Git.read(repo,["remote"]).trimmed.split(separator:"\n").map(String.init)
        // The same listing gives local/remote branches, the exact upstream OID
        // needed by force-with-lease, and every ref (including tags and stash)
        // needed to invalidate the graph without running a graph log each poll.
        let refListing=try Git.checked(repo,["for-each-ref","--sort=refname","--format=%(refname)%09%(refname:short)%09%(symref)%09%(objectname)%09%(upstream)"],read:true)
        var refOIDs:[String:String]=[:],upstreamRef=""
        var locals:[GitBranch]=[],remotes:[GitBranch]=[]
        for line in refListing.split(separator:"\n"){
            let fields=line.split(separator:"\t",omittingEmptySubsequences:false)
            guard fields.count==5 else{continue}
            let full=String(fields[0]),short=String(fields[1])
            refOIDs[full]=String(fields[3])
            if full=="refs/heads/"+s.branch{upstreamRef=String(fields[4])}
            if full.hasPrefix("refs/heads/"){locals.append(GitBranch(name:short,remote:false))}
            else if full.hasPrefix("refs/remotes/"),fields[2].isEmpty{
                remotes.append(GitBranch(name:short,remote:true))
            }
        }
        s.branches=locals+remotes
        // Git status may report a configured but deleted upstream; retain
        // the prior behavior of exposing it as unpublished (no lease OID).
        if !s.upstream.isEmpty{
            if let oid=refOIDs[upstreamRef],!oid.isEmpty{s.fetchedHead=oid}
            else {
                let upstream=Git.read(repo,["rev-parse","--verify","@{upstream}"])
                if upstream.ok{s.fetchedHead=upstream.trimmed}
                else{s.upstream="";s.ahead=0;s.behind=0}
            }
        }
        if refOIDs["refs/stash"] != nil {
            s.stashes=Git.read(repo,["stash","list","--format=%gd%x09%H%x09%gs"]).trimmed.split(separator:"\n").compactMap{l in let p=l.split(separator:"\t",maxSplits:2,omittingEmptySubsequences:false); return p.count == 3 ? GitStash(ref:String(p[0]),message:String(p[2]),oid:String(p[1])) : nil }
        }
        let wt=Git.read(repo,["worktree","list","--porcelain","-z"]).text
        var path="", b=""
        for field in wt.split(separator:"\0",omittingEmptySubsequences:false) {
            if field.hasPrefix("worktree ") { if !path.isEmpty { s.worktrees.append(GitWorktree(path:path,branch:b)) };path=String(field.dropFirst(9));b="" }
            if field.hasPrefix("branch refs/heads/") { b=String(field.dropFirst(18)) }
            if field=="detached" { b="HEAD détachée" }
        }
        if !path.isEmpty { s.worktrees.append(GitWorktree(path:path,branch:b)) }
        // Rebase/merge/sequencer markers are worktree-specific. Looking up
        // the real Git directory once is correct for linked worktrees too.
        let directory=try Git.checked(repo,["rev-parse","--absolute-git-dir"],read:true)
        let absolutePath=directory.hasSuffix("\n") ? String(directory.dropLast()):directory
        guard absolutePath.hasPrefix("/") else{throw GitFailure(message:"Impossible de localiser le dossier Git.")}
        let gitDir=URL(fileURLWithPath:absolutePath,isDirectory:true)
        do{
            for (marker,op) in [("rebase-merge","rebase"),("rebase-apply","rebase"),("MERGE_HEAD","merge"),("CHERRY_PICK_HEAD","cherry-pick"),("REVERT_HEAD","revert")]{
                if FileManager.default.fileExists(atPath:gitDir.appendingPathComponent(marker).path){s.operation=op;break}
            }
        }
        // Ref identity is enough for ordinary graph updates. Include the
        // shallow/grafts metadata as these can change topology with stable
        // ref OIDs. No history walk is needed on routine status refreshes.
        var topology=""
        do{
            let common=gitDir.appendingPathComponent("commondir")
            let commonDir:URL
            if let text=try? String(contentsOf:common,encoding:.utf8){
                let path=text.trimmingCharacters(in:.newlines)
                commonDir=path.hasPrefix("/") ? URL(fileURLWithPath:path):gitDir.appendingPathComponent(path).standardizedFileURL
            }else{commonDir=gitDir}
            for marker in ["shallow","info/grafts"]{
                let url=commonDir.appendingPathComponent(marker)
                if let data=try? Data(contentsOf:url){topology+="\0"+String(decoding:data,as:UTF8.self)}
            }
        }
        s.graphRevision=s.head+"\0"+s.branch+"\0"+refListing+topology
        return s
    }
    func pushDestination() throws -> (String,String) {
        guard branch != "HEAD détachée", !branch.isEmpty else { throw GitFailure(message:"Sélectionnez une branche locale avant de pousser.") }
        if !remote.isEmpty, remote != ".", mergeRef.hasPrefix("refs/heads/") { return (remote,mergeRef) }
        if remotes.count == 1 { return (remotes[0],"refs/heads/\(branch)") }
        if remotes.contains("origin") { return ("origin","refs/heads/\(branch)") }
        throw GitFailure(message:"Aucun remote évident. Configurez un upstream ou utilisez le terminal.")
    }
}


struct GitExecutable:Identifiable,Sendable {
    let path:String
    let label:String
    var id:String{path}
}
enum GitInstallation{
    static let home=FileManager.default.homeDirectoryForCurrentUser.path
    static let developerPath:String?={
        let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/xcode-select");p.arguments=["-p"];let pipe=Pipe();p.standardOutput=pipe;p.standardError=FileHandle.nullDevice
        do{try p.run();let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();guard p.terminationStatus==0 else{return nil};return String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)}catch{return nil}
    }()
    static func candidates()->[GitExecutable]{
        let fm=FileManager.default
        var entries=[GitExecutable(path:"/opt/homebrew/bin/git",label:"Homebrew · Apple Silicon"),GitExecutable(path:"/usr/local/bin/git",label:"Homebrew / installation locale")]
        if let developerPath{entries.append(GitExecutable(path:developerPath+"/usr/bin/git",label:"Outils Apple / Xcode"))}
        entries.append(GitExecutable(path:"/Library/Developer/CommandLineTools/usr/bin/git",label:"Command Line Tools"))
        // /usr/bin/git is a launcher, not a real installation on a fresh Mac.
        if entries.dropFirst(2).contains(where:{fm.isExecutableFile(atPath:$0.path)}){entries.append(GitExecutable(path:"/usr/bin/git",label:"Git système Apple"))}
        var seen=Set<String>()
        return entries.filter{fm.isExecutableFile(atPath:$0.path) && seen.insert($0.path).inserted}
    }
    static func resolve(preferred:String?=nil)->String?{
        let choice=preferred ?? UserDefaults.standard.string(forKey:"arborGitExecutable") ?? "automatic"
        let found=candidates()
        if choice != "automatic"{return found.first(where:{$0.path==choice})?.path}
        return found.first?.path
    }
    static var brew:String?{["/opt/homebrew/bin/brew","/usr/local/bin/brew"].first{FileManager.default.isExecutableFile(atPath:$0)}}
}

