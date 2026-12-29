import Foundation

/// A stash stores HEAD as its first parent, the recorded index as its second
/// parent, and optionally saved untracked/ignored files in a third root commit.
/// Read immutable snapshots, never apply a stash simply to obtain a preview.
enum StashScope:String,CaseIterable,Identifiable,Hashable,Sendable {
    case staged,unstaged,untracked
    var id:String{rawValue}
    var title:String{
        switch self{
        case .staged:return L10n.text("Indexés", "Staged")
        case .unstaged:return L10n.text("Non indexés", "Unstaged")
        case .untracked:return L10n.text("Non suivis", "Untracked")
        }
    }
    var explanation:String{
        switch self{
        case .staged:return L10n.text("Écart entre le commit de base et l’index enregistré lors du stash.", "Difference between base commit and index stored during stash.")
        case .unstaged:return L10n.text("Écart entre cet index et les fichiers de travail enregistrés.", "Difference between this index and stored working files.")
        case .untracked:return L10n.text("Fichiers sans suivi Git enregistrés séparément dans le stash (avec -u ou -a).", "Untracked files stored separately in the stash (with -u or -a).")
        }
    }
    var symbol:String{
        switch self{
        case .staged:return "checkmark.circle"
        case .unstaged:return "square.and.pencil"
        case .untracked:return "doc.badge.plus"
        }
    }
}

struct StashPreviewFile:Identifiable,Hashable,Sendable {
    struct ID:Hashable,Sendable {
        let scope:StashScope
        let path:String
    }
    let scope:StashScope
    let file:ReviewFile
    var id:ID{ID(scope:scope,path:file.path)}
}

struct StashPreviewSection:Sendable {
    let scope:StashScope
    let base:String?
    let target:String
    let files:[StashPreviewFile]
    var additions:Int{files.compactMap{$0.file.additions}.reduce(0,+)}
    var deletions:Int{files.compactMap{$0.file.deletions}.reduce(0,+)}
}

struct StashPreviewResult:Sendable {
    let repo:String
    let stash:GitStash
    let base:String
    let index:String
    let worktree:String
    let untracked:String?
    let sections:[StashPreviewSection]
    var files:[StashPreviewFile]{sections.flatMap(\.files)}
    var uniqueFileCount:Int{Set(files.map{$0.file.path}).count}
}

struct StashPatch:Sendable {
    let text:String
    var truncated=false
    var unavailableReason:String?=nil
}

enum GitStashPreview {
    private static let options=[
        "--no-ext-diff","--no-textconv","--color=never","--find-renames=50%",
        "--submodule=short","--ignore-submodules=none"
    ]
    /// Limit both object sizes and lines before asking Git for a textual patch.
    static let blobLimit=4*1024*1024
    static let lineLimit=20_000
    static let displayLimit=150_000

    static func load(_ repo:String,stash:GitStash)throws->StashPreviewResult{
        guard GitSafety.isOID(stash.oid),isSelector(stash.ref),GitSafety.stashMatches(repo,stash) else{
            throw GitFailure(message:L10n.text("La liste des stashes a changé depuis votre sélection. Actualisez-la et sélectionnez à nouveau le bon stash.", "The stash list changed since selection. Refresh and select the correct stash again."))
        }
        let parentIDs=try parents(repo,oid:stash.oid)
        guard parentIDs.count==2 || parentIDs.count==3 else{
            throw GitFailure(message:L10n.text("Ce commit ne possède pas la structure d’un stash Git.", "This commit does not have a Git stash structure."))
        }
        let base=parentIDs[0],index=parentIDs[1],worktree=stash.oid,untracked=parentIDs.count==3 ? parentIDs[2]:nil
        guard try parents(repo,oid:index)==[base] else{
            throw GitFailure(message:L10n.text("La structure de l’index enregistré dans ce stash n’est pas reconnue.", "The index structure stored in this stash is not recognized."))
        }
        if let untracked,try !parents(repo,oid:untracked).isEmpty{
            throw GitFailure(message:L10n.text("La structure des fichiers non suivis de ce stash n’est pas reconnue.", "The untracked file structure in this stash is not recognized."))
        }
        var sections=[
            try section(repo,scope:.staged,base:base,target:index),
            try section(repo,scope:.unstaged,base:index,target:worktree)
        ]
        if let untracked{sections.append(try section(repo,scope:.untracked,base:nil,target:untracked))}
        guard GitSafety.stashMatches(repo,stash) else{
            throw GitFailure(message:L10n.text("La liste des stashes a changé pendant la lecture. Actualisez-la et rouvrez cet aperçu.", "The stash list changed while reading. Refresh and reopen this preview."))
        }
        return StashPreviewResult(repo:repo,stash:stash,base:base,index:index,worktree:worktree,untracked:untracked,sections:sections)
    }

    private static func isSelector(_ ref:String)->Bool{
        guard ref.hasPrefix("stash@{"),ref.last=="}" else{return false}
        let n=ref.dropFirst(7).dropLast()
        return !n.isEmpty && n.allSatisfy{$0.isASCII && $0.isNumber}
    }
    private static func parents(_ repo:String,oid:String)throws->[String]{
        guard GitSafety.isOID(oid) else{throw GitFailure(message:"Identifiant Git invalide.")}
        let out=try Git.checked(repo,["rev-list","--parents","-n","1",oid,"--"],read:true)
        let fields=out.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        guard fields.first==oid,fields.allSatisfy(GitSafety.isOID) else{
            throw GitFailure(message:L10n.text("Impossible de lire la structure du commit enregistré.", "Could not read stored commit structure."))
        }
        return Array(fields.dropFirst())
    }

    private static func section(_ repo:String,scope:StashScope,base:String?,target:String)throws->StashPreviewSection{
        let names=try Git.checked(repo,diffArgs(base:base,target:target,mode:["--name-status","-z"],paths:[]),read:true)
        let stats=try Git.checked(repo,diffArgs(base:base,target:target,mode:["--numstat","-z"],paths:[]),read:true)
        let files=GitReview.combine(names,stats).map{StashPreviewFile(scope:scope,file:$0)}
        return StashPreviewSection(scope:scope,base:base,target:target,files:files)
    }

    /// All refs are immutable, resolved object IDs and paths are literal.
    private static func diffArgs(base:String?,target:String,mode:[String],paths:[String])->[String]{
        if let base{
            return ["--literal-pathspecs","diff"]+options+mode+[base,target,"--"]+paths
        }
        return ["--literal-pathspecs","show","--format=","--root"]+options+mode+[target,"--"]+paths
    }

    private static func blobSize(_ repo:String,revision:String,path:String)throws->Int{
        let size=Git.read(repo,["cat-file","-s",revision+":"+path])
        // A path is legitimately absent at one endpoint for additions/deletions.
        if !size.ok{return 0}
        guard let bytes=Int(size.trimmed),bytes>=0 else{throw GitFailure(message:L10n.text("Impossible de déterminer la taille du fichier enregistré.", "Could not determine stored file size."))}
        return bytes
    }

    static func patch(_ preview:StashPreviewResult,file:StashPreviewFile)throws->StashPatch{
        guard let section=preview.sections.first(where:{$0.scope==file.scope}),section.files.contains(file) else{
            throw GitFailure(message:L10n.text("Ce fichier n’appartient pas à cet aperçu de stash.", "This file does not belong to this stash preview."))
        }
        let f=file.file
        // Without --binary Git prints metadata rather than raw binary.
        if !f.binary {
            let additions=f.additions ?? 0,deletions=f.deletions ?? 0
            if additions>lineLimit || deletions>lineLimit || additions+deletions>lineLimit {
                return StashPatch(text:"",unavailableReason:L10n.text("Diff très volumineux : plus de \(lineLimit.formatted()) lignes modifiées. L’aperçu détaillé est omis pour rester réactif.", "Very large diff: over \(lineLimit.formatted()) changed lines. Detailed preview omitted for responsiveness."))
            }
            let left=try section.base.map{try blobSize(preview.repo,revision:$0,path:f.oldPath ?? f.path)} ?? 0
            let right=try blobSize(preview.repo,revision:section.target,path:f.path)
            if left>blobLimit || right>blobLimit {
                return StashPatch(text:"",unavailableReason:L10n.text("Fichier volumineux (plus de 4 Mio). L’aperçu détaillé est omis ; les statistiques Git restent disponibles.", "Large file (over 4 MiB). Detailed preview omitted; Git statistics remain available."))
            }
        }
        let paths=[f.path]+(f.oldPath.map{[$0]} ?? [])
        let raw=try Git.checked(preview.repo,diffArgs(base:section.base,target:section.target,mode:["--patch"],paths:paths),read:true)
        if raw.count>displayLimit{
            // Cut at the last complete line, rather than inventing a partial line.
            let prefix=raw.prefix(displayLimit)
            let clipped=prefix.lastIndex(of:"\n").map{String(prefix[..<$0])} ?? String(prefix)
            return StashPatch(text:clipped,truncated:true)
        }
        return StashPatch(text:raw)
    }
}
