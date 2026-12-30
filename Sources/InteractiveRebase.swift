import Foundation

enum InteractiveRebaseAction:String,CaseIterable,Identifiable,Sendable {
    case pick, squash, fixup, drop
    var id:String{rawValue}
    var title:String {
        switch self{
        case .pick:return L10n.text("Conserver", "Keep")
        case .squash:return L10n.text("Fusionner + message", "Combine + message")
        case .fixup:return L10n.text("Fusionner sans message", "Combine without message")
        case .drop:return L10n.text("Retirer", "Remove")
        }
    }
    var explanation:String{
        switch self{
        case .pick:return L10n.text("Rejouer ce commit comme une étape indépendante.", "Replay this commit as an independent step.")
        case .squash:return L10n.text("Fusionner avec le précédent conservé et combiner leurs messages.", "Combine with previous retained commit and merge messages.")
        case .fixup:return L10n.text("Fusionner avec le précédent conservé en gardant son message.", "Combine with previous retained commit, keeping its message.")
        case .drop:return L10n.text("Ne pas rejouer ce commit. Ses modifications peuvent disparaître.", "Do not replay this commit. Its changes may be lost.")
        }
    }
}
struct InteractiveRebaseEntry:Identifiable,Hashable,Sendable {
    let oid:String
    let subject:String
    var action:InteractiveRebaseAction = .pick
    var id:String{oid}
    var short:String{String(oid.prefix(8))}
}
struct InteractiveRebasePlan:Sendable {
    let repo:String
    let branch:String
    let head:String
    let expectedIndex:String
    let baseRef:String
    let baseOID:String
    let originalIDs:[String]
    var entries:[InteractiveRebaseEntry]
    var validationError:String?{
        guard entries.count==originalIDs.count,Set(entries.map(\.oid))==Set(originalIDs),Set(originalIDs).count==originalIDs.count,
              GitSafety.isOID(head),GitSafety.isOID(baseOID),entries.allSatisfy({GitSafety.isOID($0.oid)}) else {
            return L10n.text("La liste de commits est incohérente. Rechargez le plan.", "Commit list is inconsistent. Reload the plan.")
        }
        let retained=entries.filter{$0.action != .drop}
        guard let first=retained.first else{return L10n.text("Conservez au moins un commit.", "Keep at least one commit.")}
        guard first.action == .pick else{return L10n.text("Le premier commit conservé ne peut pas être fusionné avec un précédent.", "The first retained commit cannot be combined with a previous one.")}
        return nil
    }
    var removedCount:Int{entries.filter{$0.action == .drop}.count}
    var combinedCount:Int{entries.filter{$0.action == .squash || $0.action == .fixup}.count}
    var resultCount:Int{entries.filter{$0.action == .pick}.count}
    var isReordered:Bool{entries.map(\.oid) != originalIDs}
    var confirmationDetail:String{
        let text=[
            L10n.text("Réécrire \(entries.count) commit(s) de \(branch) sur \(baseRef) (\(baseOID.prefix(8))).", "Rewrite \(entries.count) commit(s) from \(branch) onto \(baseRef) (\(baseOID.prefix(8)))."),
            L10n.text("\(resultCount) commit(s) conservé(s), \(combinedCount) fusionné(s), \(removedCount) retiré(s).", "\(resultCount) retained, \(combinedCount) combined, \(removedCount) removed."),
            isReordered ? L10n.text("L’ordre des commits change.", "Commit order changes.") : L10n.text("L’ordre d’origine est conservé.", "Original order is retained."),
            L10n.text("Une branche de secours asternod-backup/... pointera exactement sur \(head.prefix(8)) avant toute réécriture.", "A backup branch asternod-backup/... will point exactly to \(head.prefix(8)) before rewriting."),
            L10n.text("Un conflit interrompra le rebase. Vous pourrez le résoudre, continuer ou annuler.", "A conflict will pause the rebase. Resolve it, continue or abort."),
            L10n.text("Certains commits peuvent déjà être publiés. Leurs identifiants changeront ; vérifiez la branche distante et coordonnez la mise à jour. Aucun push automatique.", "Some commits may already be published. Their IDs will change; check remote branch and coordinate the update. No automatic push.")
        ]
        return text.joined(separator:"\n\n")
    }
    func todoText()throws->String{
        if let message=validationError{throw GitFailure(message:message)}
        return entries.map{$0.action.rawValue+" "+$0.oid}.joined(separator:"\n")+"\n"
    }
}

private final class RebaseOutputBox:@unchecked Sendable{var bytes=Data()}

enum GitInteractiveRebase {
    static let maxCommits=100
    static func canonicalRef(_ input:String,snapshot:GitSnapshot)throws->String{
        if GitSafety.isOID(input){return input}
        let candidates=snapshot.branches.map{($0.name,($0.remote ? "refs/remotes/":"refs/heads/")+$0.name)}
        if let candidate=candidates.first(where:{$0.1==input}){return candidate.1}
        let matches=candidates.filter{$0.0==input}
        guard matches.count==1,let match=matches.first else{
            throw GitFailure(message:L10n.text("Choisissez une branche précise ou l’identifiant complet d’un commit.", "Choose a specific branch or the full commit ID."))
        }
        return match.1
    }
    static func resolve(_ repo:String,ref:String)throws->String{
        // Callers only pass an exact branch namespace or a full OID.
        guard GitSafety.isOID(ref) || ref.hasPrefix("refs/heads/") || ref.hasPrefix("refs/remotes/") else{
            throw GitFailure(message:L10n.text("Référence non prise en charge.", "Unsupported reference."))
        }
        let r=Git.read(repo,["rev-parse","--verify","--end-of-options",ref+"^{commit}"])
        guard r.ok,GitSafety.isOID(r.trimmed) else{throw GitFailure(message:L10n.text("Le commit de base est introuvable.", "Base commit not found."))}
        return r.trimmed
    }
    static func eligibleSnapshot(_ repo:String)throws->GitSnapshot{
        guard Git.topLevel(repo)==repo else{throw GitFailure(message:L10n.text("Le chemin du dépôt a changé. Réajoutez-le.", "The repository path has changed. Add it again."))}
        let now=try GitSnapshot.load(repo)
        guard GitSafety.isOID(now.head),now.branch != "HEAD détachée",!now.branch.isEmpty else{
            throw GitFailure(message:L10n.text("Sélectionnez une branche locale avec au moins un commit.", "Select a local branch with at least one commit."))
        }
        guard now.operation.isEmpty else{
            throw GitFailure(message:L10n.text("Une opération Git est déjà en cours. Terminez-la ou annulez-la d'abord.", "A Git operation is already in progress. Finish or abort first."))
        }
        guard !now.dirty,now.conflicts==0,now.indexSummary.isEmpty else{
            throw GitFailure(message:L10n.text("L’arbre de travail et l’index doivent être propres. Faites un commit ou un stash.", "Working tree and index must be clean. Commit or stash first."))
        }
        return now
    }
    static func commitIDs(_ repo:String,base:String,head:String)throws->[String]{
        guard GitSafety.isOID(base),GitSafety.isOID(head) else{throw GitFailure(message:L10n.text("Référence invalide.", "Invalid reference."))}
        let common=Git.read(repo,["merge-base",base,head])
        guard common.ok,GitSafety.isOID(common.trimmed) else{throw GitFailure(message:L10n.text("Les historiques n’ont pas d’ancêtre commun.", "Histories have no common ancestor."))}
        let range=base+".."+head
        let merged=Git.read(repo,["rev-list","--merges","--max-count=1",range,"--"])
        guard merged.ok else{throw GitFailure(message:L10n.text("Impossible de vérifier l’historique de fusion.", "Could not verify merge history."))}
        guard merged.trimmed.isEmpty else{throw GitFailure(message:L10n.text("Cette plage contient un commit de fusion. Asternod refuse de linéariser ou de perdre sa topologie automatiquement. Choisissez une plage sans fusion.", "This range contains a merge commit. Asternod will not automatically linearize it or lose its topology. Choose a range without merges."))}
        let output=try Git.checked(repo,["rev-list","--reverse","--topo-order",range,"--"],read:true)
        let ids=output.split(whereSeparator:\.isWhitespace).map(String.init)
        guard ids.allSatisfy({GitSafety.isOID($0)}),Set(ids).count==ids.count else{throw GitFailure(message:"Historique illisible.")}
        guard !ids.isEmpty else{throw GitFailure(message:L10n.text("Aucun commit à rejouer depuis cette base.", "No commits to replay from this base."))}
        guard ids.count<=maxCommits else{throw GitFailure(message:L10n.text("La plage contient plus de \(maxCommits) commits. Sélectionnez une base plus proche.", "Range contains more than \(maxCommits) commits. Select a closer base."))}
        return ids
    }
    static func load(_ repo:String,base input:String)throws->InteractiveRebasePlan{
        let snapshot=try eligibleSnapshot(repo)
        let ref=try canonicalRef(input,snapshot:snapshot)
        let oid=try resolve(repo,ref:ref)
        let ids=try commitIDs(repo,base:oid,head:snapshot.head)
        let entries=try ids.map{sha in
            let title=try Git.checked(repo,["show","-s","--format=%s",sha,"--"],read:true).trimmingCharacters(in:.whitespacesAndNewlines)
            return InteractiveRebaseEntry(oid:sha,subject:title.isEmpty ? "(sans sujet)":title)
        }
        let current=try eligibleSnapshot(repo)
        guard current.head==snapshot.head,current.branch==snapshot.branch,current.indexSummary==snapshot.indexSummary,
              try resolve(repo,ref:ref)==oid else{throw GitFailure(message:L10n.text("La branche, HEAD ou la base a changé pendant le chargement.", "Branch, HEAD or base changed while loading."))}
        return InteractiveRebasePlan(repo:repo,branch:snapshot.branch,head:snapshot.head,expectedIndex:snapshot.indexSummary,baseRef:ref,baseOID:oid,originalIDs:ids,entries:entries)
    }
    static func validateCurrent(_ repo:String,plan:InteractiveRebasePlan)throws{
        guard plan.repo==repo else{throw GitFailure(message:L10n.text("Le dépôt a changé.", "The repository has changed."))}
        _=try plan.todoText()
        let current=try eligibleSnapshot(repo)
        guard current.branch==plan.branch,current.head==plan.head,current.indexSummary==plan.expectedIndex else{
            throw GitFailure(message:L10n.text("HEAD, la branche ou l’index a changé depuis la préparation. Rechargez le plan.", "HEAD, branch or index changed since preparation. Reload the plan."))
        }
        guard try canonicalRef(plan.baseRef,snapshot:current)==plan.baseRef,try resolve(repo,ref:plan.baseRef)==plan.baseOID else{
            throw GitFailure(message:L10n.text("La base a changé depuis la préparation. Rechargez le plan.", "Base changed since preparation. Reload the plan."))
        }
        guard try commitIDs(repo,base:plan.baseOID,head:plan.head)==plan.originalIDs else{
            throw GitFailure(message:L10n.text("L’historique a changé depuis la préparation. Rechargez le plan.", "History changed since preparation. Reload the plan."))
        }
    }
    static func execute(_ repo:String,plan:InteractiveRebasePlan)throws->GitOutput{
        try validateCurrent(repo,plan:plan)
        guard let binary=GitInstallation.resolve() else{throw GitFailure(message:L10n.text("Git est introuvable.", "Git not found."))}
        // The script itself is constant. The executable, repository, exact refs
        // and paths are separate environment variables, never interpolated into shell code.
        // The todo contains only a typed command and full validated hexadecimal OIDs.
        let temp=URL(fileURLWithPath:"/private/tmp/asternod-rebase-"+UUID().uuidString,isDirectory:true)
        let fm=FileManager.default
        try fm.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer{try? fm.removeItem(at:temp)}
        let script=temp.appendingPathComponent("sequence-editor")
        let generated=temp.appendingPathComponent("todo")
        let expected=temp.appendingPathComponent("expected")
        try plan.todoText().write(to:generated,atomically:false,encoding:.utf8)
        try (plan.originalIDs.joined(separator:"\n")+"\n").write(to:expected,atomically:false,encoding:.utf8)
        let editor=#"""
        #!/bin/sh
        set -eu
        fail() { printf '%s\n' "Asternod : le plan Git a changé ; rebase refusé." >&2; exit 93; }
        [ "$#" -eq 1 ] || fail
        [ "$("$ASTERNOD_REBASE_GIT" -C "$ASTERNOD_REBASE_REPO" symbolic-ref --quiet HEAD)" = "$ASTERNOD_REBASE_BRANCH" ] || fail
        [ "$("$ASTERNOD_REBASE_GIT" -C "$ASTERNOD_REBASE_REPO" rev-parse --verify HEAD)" = "$ASTERNOD_REBASE_HEAD" ] || fail
        [ "$("$ASTERNOD_REBASE_GIT" -C "$ASTERNOD_REBASE_REPO" rev-parse --verify --end-of-options "$ASTERNOD_REBASE_BASE_REF^{commit}")" = "$ASTERNOD_REBASE_BASE_OID" ] || fail
        [ -z "$("$ASTERNOD_REBASE_GIT" -C "$ASTERNOD_REBASE_REPO" status --porcelain=v1 --untracked-files=all)" ] || fail
        /usr/bin/awk 'NF == 0 { next } $1 ~ /^#/ { next } $1 != "pick" { exit 1 } { print $2 }' "$1" > "$ASTERNOD_REBASE_TEMP/observed" || fail
        /usr/bin/cmp -s "$ASTERNOD_REBASE_TEMP/observed" "$ASTERNOD_REBASE_TEMP/expected" || fail
        /bin/cat "$ASTERNOD_REBASE_TEMP/todo" > "$1"
        """#
        try editor.write(to:script,atomically:false,encoding:.utf8)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:script.path)
        let backup="refs/heads/asternod-backup/"+UUID().uuidString.lowercased()
        let created=Git.run(repo,["update-ref","--create-reflog",backup,plan.head,""])
        guard created.ok else{throw GitFailure(message:L10n.text("Impossible de créer la branche de secours. Rebase annulé.\n", "Could not create backup branch. Rebase aborted.\n")+created.trimmed)}
        // Validate after backup creation, so a change between choosing and confirming cannot
        // be ignored. The editor below validates again before submitting the actual todo.
        let backupName=String(backup.dropFirst("refs/heads/".count))
        do{try validateCurrent(repo,plan:plan)}catch{
            throw GitFailure(message:error.localizedDescription+L10n.text("\nBranche de secours : ", "\nBackup branch: ")+backupName)
        }
        let args=["-C",repo,"-c","core.quotepath=false","-c","core.abbrev=no",
                  "-c","rebase.abbreviateCommands=false","-c","rebase.instructionFormat=%s",
                  "-c","rebase.updateRefs=false","-c","rebase.autosquash=false",
                  "rebase","--interactive","--no-autostash","--no-autosquash","--no-update-refs",
                  "--no-rebase-merges","--no-fork-point",
                  "--keep-empty","--empty=keep","--reapply-cherry-picks","--force-rebase",
                  "--onto",plan.baseOID,plan.baseOID]
        let process=Process()
        process.executableURL=URL(fileURLWithPath:binary)
        process.currentDirectoryURL=URL(fileURLWithPath:"/",isDirectory:true)
        process.arguments=args
        var env=ProcessInfo.processInfo.environment
        env["PATH"]="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:"+(env["PATH"] ?? "")
        env["GIT_TERMINAL_PROMPT"]="0";env["GIT_PAGER"]="cat";env["GIT_EDITOR"]="true";env["LC_ALL"]="C"
        // This absolute path uses only a literal prefix and UUID; still quote for Git's shell.
        env["GIT_SEQUENCE_EDITOR"]="'"+script.path.replacingOccurrences(of:"'",with:"'\\''")+"'"
        for key in ["GIT_DIR","GIT_WORK_TREE","GIT_INDEX_FILE","GIT_COMMON_DIR","GIT_OBJECT_DIRECTORY","GIT_ALTERNATE_OBJECT_DIRECTORIES","GIT_NAMESPACE"]{env.removeValue(forKey:key)}
        env["ASTERNOD_REBASE_GIT"]=binary
        env["ASTERNOD_REBASE_REPO"]=repo
        env["ASTERNOD_REBASE_BRANCH"]="refs/heads/"+plan.branch
        env["ASTERNOD_REBASE_HEAD"]=plan.head
        env["ASTERNOD_REBASE_BASE_REF"]=plan.baseRef
        env["ASTERNOD_REBASE_BASE_OID"]=plan.baseOID
        env["ASTERNOD_REBASE_TEMP"]=temp.path
        process.environment=env
        process.standardInput=FileHandle.nullDevice
        let stdout=Pipe(),stderr=Pipe()
        process.standardOutput=stdout;process.standardError=stderr
        do{
            try process.run()
            let errors=RebaseOutputBox(),group=DispatchGroup()
            group.enter()
            DispatchQueue.global(qos:.utility).async{errors.bytes=stderr.fileHandleForReading.readDataToEndOfFile();group.leave()}
            let out=stdout.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit();group.wait()
            let text=String(decoding:out,as:UTF8.self)+String(decoding:errors.bytes,as:UTF8.self)
            let current=try? GitSnapshot.load(repo)
            let hint=process.terminationStatus != 0 && current?.operation=="rebase" ? L10n.text("\nLe rebase est en pause. Résolvez les conflits puis continuez, ou annulez.", "\nRebase is paused. Resolve conflicts and continue, or abort."):""
            return GitOutput(status:process.terminationStatus,text:text+L10n.text("\nBranche de secours : ", "\nBackup branch: ")+backupName+hint)
        }catch{return GitOutput(status:-1,text:error.localizedDescription+L10n.text("\nBranche de secours : ", "\nBackup branch: ")+backupName)}
    }
}
