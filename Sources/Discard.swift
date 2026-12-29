import Foundation

enum DiscardMode:Sendable {case working,all}
struct DiscardRequest:Sendable{
    let file:GitFile;let mode:DiscardMode;let index:String;let fingerprint:String;let head:String
}
enum GitDiscard{
    static func canDiscard(_ file:GitFile,mode:DiscardMode)->Bool{
        !file.conflict && file.oldPath==nil && (mode == .working ? file.unstaged : file.staged)
    }
    static func safeURL(_ repo:String,_ path:String)throws->URL{
        let components=path.split(separator:"/",omittingEmptySubsequences:false)
        guard !components.isEmpty,components.allSatisfy({!$0.isEmpty && $0 != "." && $0 != ".." && $0.lowercased() != ".git"}) else{throw GitFailure(message:L10n.text("Chemin de fichier non valide.", "Invalid file path."))}
        let root=URL(fileURLWithPath:repo,isDirectory:true).resolvingSymlinksInPath().standardizedFileURL
        let url=root.appendingPathComponent(path).standardizedFileURL
        let parent=url.deletingLastPathComponent()
        guard parent.resolvingSymlinksInPath().standardizedFileURL.path==parent.path,url.path.hasPrefix(root.path+"/") else{throw GitFailure(message:L10n.text("Les chemins traversant un lien symbolique ne sont pas pris en charge.", "Paths traversing symbolic links are not supported."))}
        return url
    }
    static func fingerprint(_ repo:String,_ path:String)throws->String{
        let url=try safeURL(repo,path)
        let attrs:[FileAttributeKey:Any]
        do{attrs=try FileManager.default.attributesOfItem(atPath:url.path)}
        catch{if (error as NSError).code==NSFileNoSuchFileError || (error as NSError).code==NSFileReadNoSuchFileError{return "absent"};throw error}
        guard attrs[.type] as? FileAttributeType == .typeRegular else{throw GitFailure(message:L10n.text("Les dossiers, sous-modules et liens symboliques doivent être traités séparément.", "Folders, submodules and symbolic links must be handled separately."))}
        let hash=try Git.checked(repo,["hash-object","--no-filters","--",path],read:true)
        return hash.trimmingCharacters(in:.whitespacesAndNewlines)+":"+((attrs[.posixPermissions] as? NSNumber)?.stringValue ?? "")
    }
    static func prepare(_ repo:String,file:GitFile,mode:DiscardMode,snapshot:GitSnapshot)throws->DiscardRequest{
        guard snapshot.operation.isEmpty,canDiscard(file,mode:mode),snapshot.files.filter({$0.path==file.path}).count==1,snapshot.files.contains(file) else{throw GitFailure(message:L10n.text("Le fichier ou l'opération Git a changé ; actualisez avant de recommencer.", "The file or Git operation changed; refresh before retrying."))}
        if mode == .all && snapshot.head.isEmpty{throw GitFailure(message:L10n.text("Aucun commit HEAD disponible pour restaurer le fichier. Désindexez-le d'abord.", "No HEAD commit available to restore the file. Unstage it first."))}
        let index=try Git.checked(repo,["--literal-pathspecs","ls-files","--stage","-z","--",file.path],read:true)
        let stamp=try fingerprint(repo,file.path)
        if file.untracked && stamp=="absent"{throw GitFailure(message:L10n.text("Le fichier n’existe plus. Actualisez le dépôt.", "The file no longer exists. Refresh the repository."))}
        return DiscardRequest(file:file,mode:mode,index:index,fingerprint:stamp,head:snapshot.head)
    }
    static func apply(_ repo:String,request:DiscardRequest,trash:(URL)throws->Void={url in try FileManager.default.trashItem(at:url,resultingItemURL:nil)})throws->GitOutput{
        let now=try GitSnapshot.load(repo)
        let actual=try prepare(repo,file:request.file,mode:request.mode,snapshot:now)
        guard actual.index==request.index,actual.fingerprint==request.fingerprint,actual.head==request.head else{throw GitFailure(message:L10n.text("Le fichier, l’index ou HEAD a changé depuis la confirmation. Aucune modification effectuée.", "The file, index or HEAD changed since confirmation. No changes were made."))}
        if request.file.untracked{
            try trash(try safeURL(repo,request.file.path))
            return GitOutput(status:0,text:L10n.text("Fichier déplacé vers la Corbeille macOS.", "File moved to macOS Trash."))
        }
        let args=request.mode == .all ? ["--literal-pathspecs","restore","--source=HEAD","--staged","--worktree","--",request.file.path] : ["--literal-pathspecs","restore","--worktree","--",request.file.path]
        return Git.run(repo,args)
    }
}

