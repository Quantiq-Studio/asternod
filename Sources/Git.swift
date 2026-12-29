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
struct GitSnapshot: Sendable {
    var branch = "HEAD"; var upstream = ""; var ahead=0; var behind=0
    var files:[GitFile]=[]; var branches:[GitBranch]=[]; var stashes:[GitStash]=[]
    var worktrees:[GitWorktree]=[]; var remotes:[String]=[]
    var remote = ""; var mergeRef = ""; var operation = ""; var history=""
    var head = ""; var fetchedHead = ""; var indexSummary = ""; var workingNumstat = ""; var stagedNumstat = ""
    var dirty:Bool { !files.isEmpty }
    var conflicts:Int { files.filter(\.conflict).count }
    static func load(_ repo:String) throws -> GitSnapshot {
        var s=GitSnapshot()
        let data = try Git.checked(repo,["status","--porcelain=v1","-z","--untracked-files=all"],read:true)
        let parts=data.split(separator:"\0",omittingEmptySubsequences:true).map(String.init)
        var cursor=0
        while cursor<parts.count {
            let item=parts[cursor];cursor+=1
            guard item.count>=3 else { continue }
            let code=String(item.prefix(2)); let path=String(item.dropFirst(3))
            let renamed = (code.contains("R") || code.contains("C")) && cursor<parts.count
            let old = renamed ? parts[cursor] : nil
            if renamed {cursor+=1}
            s.files.append(GitFile(code:code,path:path,oldPath:old))
        }
        s.indexSummary=Git.read(repo,["diff","--cached","--raw","--no-abbrev","-z","--no-ext-diff"]).text
        s.workingNumstat=Git.read(repo,["diff","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text
        s.stagedNumstat=Git.read(repo,["diff","--cached","--numstat","-z","--no-ext-diff","--no-textconv","--find-renames"]).text
        let branch=Git.read(repo,["symbolic-ref","--quiet","--short","HEAD"])
        s.branch=branch.ok ? branch.trimmed : "HEAD détachée"
        let head=Git.read(repo,["rev-parse","HEAD"]); s.head=head.ok ? head.trimmed : ""
        let up=Git.read(repo,["rev-parse","--abbrev-ref","--symbolic-full-name","@{upstream}"])
        if up.ok {
            s.upstream=up.trimmed
            let counts=Git.read(repo,["rev-list","--left-right","--count","HEAD...@{upstream}"]).trimmed.split(whereSeparator:{$0.isWhitespace})
            if counts.count==2 { s.ahead=Int(counts[0]) ?? 0; s.behind=Int(counts[1]) ?? 0 }
        }
        let remote=Git.read(repo,["config","--get","branch.\(s.branch).remote"])
        let merge=Git.read(repo,["config","--get","branch.\(s.branch).merge"])
        s.remote=remote.ok ? remote.trimmed : ""; s.mergeRef=merge.ok ? merge.trimmed : ""
        s.remotes=Git.read(repo,["remote"]).trimmed.split(separator:"\n").map(String.init)
        let local=Git.read(repo,["for-each-ref","--sort=refname","--format=%(refname:short)","refs/heads"]).trimmed
        let distant=Git.read(repo,["for-each-ref","--sort=refname","--format=%(refname:short)%09%(symref)","refs/remotes"]).trimmed
        s.branches=local.split(separator:"\n").map{ GitBranch(name:String($0),remote:false) } + distant.split(separator:"\n").compactMap{ line in
            let p=line.split(separator:"\t",omittingEmptySubsequences:false)
            guard !p.isEmpty, p.count == 1 || p[1].isEmpty else { return nil }
            return GitBranch(name:String(p[0]),remote:true)
        }
        s.stashes=Git.read(repo,["stash","list","--format=%gd%x09%H%x09%gs"]).trimmed.split(separator:"\n").compactMap{ l in
            let p=l.split(separator:"\t",maxSplits:2,omittingEmptySubsequences:false)
            return p.count == 3 ? GitStash(ref:String(p[0]),message:String(p[2]),oid:String(p[1])) : nil
        }
        let wt=Git.read(repo,["worktree","list","--porcelain","-z"]).text
        var path="", b=""
        for field in wt.split(separator:"\0",omittingEmptySubsequences:false) {
            if field.hasPrefix("worktree ") { if !path.isEmpty { s.worktrees.append(GitWorktree(path:path,branch:b)) };path=String(field.dropFirst(9));b="" }
            if field.hasPrefix("branch refs/heads/") { b=String(field.dropFirst(18)) }
            if field=="detached" { b="HEAD détachée" }
        }
        if !path.isEmpty { s.worktrees.append(GitWorktree(path:path,branch:b)) }
        for (marker,op) in [("rebase-merge","rebase"),("rebase-apply","rebase"),("MERGE_HEAD","merge"),("CHERRY_PICK_HEAD","cherry-pick"),("REVERT_HEAD","revert")] {
            let g=Git.read(repo,["rev-parse","--git-path",marker])
            if g.ok {
                let p=g.trimmed.hasPrefix("/") ? g.trimmed : URL(fileURLWithPath:repo).appendingPathComponent(g.trimmed).path
                if FileManager.default.fileExists(atPath:p) { s.operation=op; break }
            }
        }
        if !s.upstream.isEmpty {
            let oid=Git.read(repo,["rev-parse","@{upstream}"]); if oid.ok { s.fetchedHead=oid.trimmed }
        }
        s.history=Git.read(repo,["log","--graph","--all","--format=%h%x1f%s%x1f%an%x1f%at%x1f%D","--decorate=short","--color=never","-n","120"]).text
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

