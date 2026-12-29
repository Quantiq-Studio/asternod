import Foundation

enum ComparisonRefKind:String,CaseIterable,Sendable {
    case head,local,remote,tag
    var title:String {
        switch self {
        case .head:return L10n.text("Référence active", "Active reference")
        case .local:return "Branches locales"
        case .remote:return L10n.text("Branches distantes · références locales", "Remote branches · local references")
        case .tag:return "Tags"
        }
    }
}
struct ComparisonRef:Identifiable,Hashable,Sendable {
    let name:String
    let revision:String
    let kind:ComparisonRefKind
    var id:String{revision}
}

struct ComparisonCommit:Equatable,Sendable {
    let input:String
    let name:String
    let hash:String
    var shortHash:String{String(hash.prefix(12))}
}
struct ReferenceComparisonResult:Sendable {
    let repo:String
    let left:ComparisonCommit
    let right:ComparisonCommit
    let review:ReviewResult
    /// Commits reachable only from the left/right pinned commit, respectively.
    var leftOnly:Int{review.behind}
    var rightOnly:Int{review.ahead}
    var files:[ReviewFile]{review.files}
    var added:Int{review.added}
    var deleted:Int{review.deleted}
}

enum ReferenceComparison {
    private static let diffOptions=["--no-ext-diff","--no-textconv","--color=never","--find-renames","--submodule=short"]
    private static func normalized(_ repo:String)->String {
        URL(fileURLWithPath:repo).standardizedFileURL.resolvingSymlinksInPath().path
    }
    private static func isHash(_ value:String)->Bool {
        (value.count==40 || value.count==64) && value.utf8.allSatisfy{(48...57).contains($0) || (97...102).contains($0)}
    }
    private static func isHashPrefix(_ value:String)->Bool {
        (4...64).contains(value.count) && value.utf8.allSatisfy{(48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)}
    }
    // Git may lazy-fetch objects during otherwise local read commands in a
    // partial clone. Refuse those repositories until a fully local checkout
    // is available, rather than silently contact a promisor remote.
    private static func requireLocalObjects(_ repo:String)throws {
        let config=Git.read(repo,["config","--get-regexp","^(extensions\\.partialclone|remote\\..*\\.promisor)$"])
        if config.ok, !config.trimmed.isEmpty{
            let partial=config.text.split(separator:"\n").contains{line in
                let parts=line.split(maxSplits:1,whereSeparator:{$0.isWhitespace})
                guard !parts.isEmpty else{return false}
                if parts[0].lowercased()=="extensions.partialclone"{return true}
                guard parts.count==2 else{return true}
                return !["false","no","off","0"].contains(parts[1].lowercased())
            }
            if partial{throw GitFailure(message:L10n.text("Clone partiel détecté : Git peut télécharger des objets manquants. Cette comparaison hors ligne exige un dépôt complet.", "Partial clone detected: Git may download missing objects. This offline comparison requires a complete repository."))}
        }else if config.status != 1 {
            throw GitFailure(message:L10n.text("Impossible de vérifier que le dépôt est utilisable sans accès réseau.", "Could not verify repository is usable offline."))
        }
    }
    static func loadRefs(_ repo:String)throws->[ComparisonRef] {
        let listing=try Git.checked(repo,["for-each-ref","--sort=refname","--format=%(refname)%00%(symref)","refs/heads","refs/remotes","refs/tags"],read:true)
        var refs:[ComparisonRef]=[ComparisonRef(name:"HEAD",revision:"HEAD",kind:.head)]
        for row in listing.components(separatedBy:"\n") where !row.isEmpty {
            let ref=String(row.split(separator:"\0",omittingEmptySubsequences:false).first ?? "")
            guard !ref.isEmpty else{continue}
            for (prefix,kind) in [("refs/heads/",ComparisonRefKind.local),("refs/remotes/",ComparisonRefKind.remote),("refs/tags/",ComparisonRefKind.tag)] where ref.hasPrefix(prefix) {
                refs.append(ComparisonRef(name:String(ref.dropFirst(prefix.count)),revision:ref,kind:kind))
                break
            }
        }
        return refs
    }
    static func resolve(_ repo:String,_ input:String,refs:[ComparisonRef])throws->ComparisonCommit {
        let value=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,value.count<=1024,!value.hasPrefix("-"),!value.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else {
            throw GitFailure(message:L10n.text("Saisissez une référence ou le SHA d’un commit valide.", "Enter a reference or valid commit SHA."))
        }
        let revision:String
        let name:String
        if let exact=refs.first(where:{$0.revision==value}) {
            revision=exact.revision; name=exact.name
        }else {
            let matching=refs.filter{$0.name==value}
            guard matching.count<=1 else{throw GitFailure(message:L10n.text("« \(value) » désigne plusieurs références. Choisissez la branche ou le tag dans la liste.", "“\(value)” matches multiple references. Choose the branch or tag in the list."))}
            if let ref=matching.first {
                // A short ref named like a SHA can be ambiguous: require selection by full ref.
                guard !isHashPrefix(value) else{throw GitFailure(message:L10n.text("« \(value) » est ambigu. Sélectionnez sa référence complète ou indiquez le SHA complet.", "“\(value)” is ambiguous. Select its full reference or enter the full SHA."))}
                revision=ref.revision;name=ref.name
            }else if isHashPrefix(value) {
                revision=value.lowercased();name=value
            }else {
                throw GitFailure(message:L10n.text("Référence « \(value) » introuvable. Choisissez une branche ou un tag, ou saisissez le SHA d’un commit.", "Reference “\(value)” not found. Choose a branch or tag, or enter a commit SHA."))
            }
        }
        // Never feed user input to a shell. The end-of-options marker prevents
        // option interpretation; ^{commit} rejects refs pointing to non-commit objects.
        try requireLocalObjects(repo)
        let result=Git.read(repo,["--no-replace-objects","rev-parse","--verify","--end-of-options",revision+"^{commit}"])
        let hash=result.trimmed
        guard result.ok,isHash(hash) else{
            throw GitFailure(message:L10n.text("« \(value) » ne désigne pas un commit unique et valide dans ce dépôt.", "“\(value)” does not identify a unique valid commit in this repository."))
        }
        // A pasted abbreviated SHA must be the prefix of the resolved commit;
        // it must not be interpreted as a different symbolic reference.
        guard !isHashPrefix(revision) || hash.hasPrefix(revision.lowercased()) else {
            throw GitFailure(message:L10n.text("Le SHA saisi n’identifie pas un commit unique.", "The entered SHA does not identify a unique commit."))
        }
        return ComparisonCommit(input:input,name:name,hash:hash)
    }
    static func compare(_ repo:String,left:String,right:String)throws->ReferenceComparisonResult {
        let refs=try loadRefs(repo)
        let a=try resolve(repo,left,refs:refs)
        // If exactly the same selection is requested, pin once, even if HEAD moves.
        let b=left.trimmingCharacters(in:.whitespacesAndNewlines)==right.trimmingCharacters(in:.whitespacesAndNewlines) ? a : try resolve(repo,right,refs:refs)
        return try pinned(repo,left:a,right:b)
    }
    static func reverse(_ repo:String,comparison:ReferenceComparisonResult)throws->ReferenceComparisonResult {
        guard normalized(repo)==comparison.repo else{throw GitFailure(message:L10n.text("Le dépôt de la comparaison a changé.", "Comparison repository changed."))}
        return try pinned(repo,left:comparison.right,right:comparison.left)
    }
    private static func pinned(_ repo:String,left:ComparisonCommit,right:ComparisonCommit)throws->ReferenceComparisonResult {
        guard isHash(left.hash),isHash(right.hash) else{throw GitFailure(message:L10n.text("Identifiant de commit invalide.", "Invalid commit ID."))}
        try requireLocalObjects(repo)
        let args=["--no-replace-objects","diff"]+diffOptions
        let names=try Git.checked(repo,args+["--name-status","-z",left.hash,right.hash,"--"],read:true)
        let stats=try Git.checked(repo,args+["--numstat","-z",left.hash,right.hash,"--"],read:true)
        let raw=try Git.checked(repo,["--no-replace-objects","rev-list","--left-right","--count",left.hash+"..."+right.hash,"--"],read:true)
        let counts=raw.split(whereSeparator:{$0.isWhitespace})
        guard counts.count==2,let leftOnly=Int(counts[0]),let rightOnly=Int(counts[1]),leftOnly>=0,rightOnly>=0 else{throw GitFailure(message:L10n.text("Impossible de lire la divergence entre les commits.", "Could not read divergence between commits."))}
        let review=ReviewResult(files:GitReview.combine(names,stats),base:left.hash,target:right.hash,ahead:rightOnly,behind:leftOnly)
        return ReferenceComparisonResult(repo:normalized(repo),left:left,right:right,review:review)
    }
    static func file(_ repo:String,comparison:ReferenceComparisonResult,file:ReviewFile)throws->String {
        guard normalized(repo)==comparison.repo,isHash(comparison.left.hash),isHash(comparison.right.hash),comparison.files.contains(file) else {
            throw GitFailure(message:L10n.text("Ce fichier n’appartient pas à la comparaison affichée.", "This file does not belong to the displayed comparison."))
        }
        try requireLocalObjects(repo)
        let paths=[file.path]+(file.oldPath.map{[$0]} ?? [])
        return try Git.checked(repo,["--no-replace-objects","--literal-pathspecs","diff"]+diffOptions+["--patch",comparison.left.hash,comparison.right.hash,"--"]+paths,read:true)
    }
}
