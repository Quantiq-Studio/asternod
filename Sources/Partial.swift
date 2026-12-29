import Foundation

enum PartialAction:String,Sendable {
    case stage,unstage,discard
    var reversed:Bool{self != .stage}
    var indexOnly:Bool{self != .discard}
    var title:String{switch self{case .stage:return L10n.text("Indexer la sélection", "Stage selection");case .unstage:return L10n.text("Désindexer la sélection", "Unstage selection");case .discard:return L10n.text("Écarter la sélection", "Discard selection")}}
}
struct PatchLine:Identifiable,Hashable,Sendable {
    enum Kind:Character,Sendable{case context=" ",added="+",removed="-"}
    let id:Int;let kind:Kind;let text:String;let old:Int?;let new:Int?
    var changed:Bool{kind != .context}
}
struct PatchHunk:Identifiable,Sendable {
    let id:Int;let oldStart:Int;let newStart:Int;let oldCount:Int;let newCount:Int;let title:String;let lines:[PatchLine]
    var selectable:Set<Int>{Set(lines.filter(\.changed).map(\.id))}
}
struct PartialPatch:Sendable {
    let header:[String];let hunks:[PatchHunk]
    var selectable:Set<Int>{hunks.reduce(into:Set<Int>()){$0.formUnion($1.selectable)}}
    static func parse(_ raw:String)throws->PartialPatch{
        guard !raw.contains("\u{FFFD}"),!raw.contains("\\ No newline at end of file"),!raw.contains("… aperçu tronqué"),!raw.contains("… truncated preview") else{throw GitFailure(message:L10n.text("Diff non pris en charge en sélection partielle (encodage, fin de ligne ou aperçu tronqué).", "Diff unsupported for partial selection (encoding, line ending or truncated preview)."))}
        let rx=try NSRegularExpression(pattern:"^@@ -([0-9]+)(?:,([0-9]+))? \\+([0-9]+)(?:,([0-9]+))? @@(.*)$")
        var lines=raw.components(separatedBy:"\n");if lines.last==""{lines.removeLast()}
        guard lines.filter({$0.hasPrefix("diff --git ")}).count==1,!lines.contains(where:{$0.hasPrefix("new file mode ") || $0.hasPrefix("deleted file mode ") || $0.hasPrefix("old mode ") || $0.hasPrefix("new mode ") || $0.hasPrefix("rename from ") || $0.hasPrefix("copy from ") || $0.hasPrefix("Binary files ") || $0.hasPrefix("GIT binary patch")}) else{throw GitFailure(message:L10n.text("Sélection partielle réservée aux modifications de fichiers texte suivis, sans changement de type ou renommage.", "Partial selection is limited to tracked text-file changes without type changes or renames."))}
        guard let diffHeader=lines.first(where:{$0.hasPrefix("diff --git ")}),let minus=lines.first(where:{$0.hasPrefix("--- ")}),let plus=lines.first(where:{$0.hasPrefix("+++ ")}),!minus.contains("/dev/null"),!plus.contains("/dev/null") else{throw GitFailure(message:L10n.text("Pas de diff texte exploitable.", "No usable text diff."))}
        var hunks:[PatchHunk]=[],i=0
        while i<lines.count{
            if !lines[i].hasPrefix("@@"){i+=1;continue}
            let h=lines[i]
            guard let m=rx.firstMatch(in:h,range:NSRange(h.startIndex...,in:h)) else{throw GitFailure(message:"Hunk non pris en charge.")}
            func value(_ n:Int,_ defaultValue:Int)->Int{guard let range=Range(m.range(at:n),in:h) else{return defaultValue};return Int(h[range]) ?? defaultValue}
            let os=value(1,0),oc=value(2,1),ns=value(3,0),nc=value(4,1);var a=os,b=ns;let headID=i;i+=1
            var body:[PatchLine]=[]
            while i<lines.count && !lines[i].hasPrefix("@@"){
                let l=lines[i];guard let ch=l.first,let kind=PatchLine.Kind(rawValue:ch) else{throw GitFailure(message:"Diff incomplet ou non textuel.")}
                let old=kind == .added ? nil:a;let new=kind == .removed ? nil:b
                body.append(PatchLine(id:i,kind:kind,text:String(l.dropFirst()),old:old,new:new))
                if old != nil{a+=1};if new != nil{b+=1};i+=1
            }
            guard a-os==oc,b-ns==nc else{throw GitFailure(message:L10n.text("Diff incomplet : la sélection partielle a été bloquée.", "Incomplete diff: partial selection blocked."))}
            hunks.append(PatchHunk(id:headID,oldStart:os,newStart:ns,oldCount:oc,newCount:nc,title:h,lines:body))
        }
        guard !hunks.isEmpty else{throw GitFailure(message:L10n.text("Aucun bloc de changements textuels.", "No textual change blocks."))}
        return PartialPatch(header:[diffHeader,minus,plus],hunks:hunks)
    }
    func make(selection:Set<Int>,reverse:Bool)throws->String{
        let selected=selection.intersection(selectable)
        guard !selected.isEmpty,selected.count==selection.count else{throw GitFailure(message:L10n.text("Sélection vide ou périmée.", "Selection empty or outdated."))}
        var result=header,offset=0
        for h in hunks where !h.selectable.isDisjoint(with:selected){
            let rows:[PatchLine]
            if reverse{
                // Reverse each contiguous replacement, preserving the original line identities.
                var reversed:[PatchLine]=[],i=0
                while i<h.lines.count{
                    if h.lines[i].kind == .context {reversed.append(h.lines[i]);i+=1;continue}
                    var group:[PatchLine]=[]
                    while i<h.lines.count && h.lines[i].kind != .context{group.append(h.lines[i]);i+=1}
                    for l in group.filter({$0.kind == .added}){reversed.append(PatchLine(id:l.id,kind:.removed,text:l.text,old:l.new,new:nil))}
                    for l in group.filter({$0.kind == .removed}){reversed.append(PatchLine(id:l.id,kind:.added,text:l.text,old:nil,new:l.old))}
                }
                rows=reversed
            }else{rows=h.lines}
            var body:[String]=[],oc=0,nc=0,actualChanges=0
            for l in rows{
                switch l.kind{
                case .context:body.append(" "+l.text);oc+=1;nc+=1
                case .removed:
                    if selected.contains(l.id){body.append("-"+l.text);oc+=1;actualChanges+=1}
                    else{body.append(" "+l.text);oc+=1;nc+=1}
                case .added:
                    if selected.contains(l.id){body.append("+"+l.text);nc+=1;actualChanges+=1}
                }
            }
            guard actualChanges>0 else{continue}
            let start=reverse ? h.newStart:h.oldStart
            var target=start+offset
            if oc==0 && nc>0{target+=1}
            else if oc>0 && nc==0{target=max(0,target-1)}
            result.append("@@ -\(start),\(oc) +\(target),\(nc) @@")
            result.append(contentsOf:body)
            offset+=nc-oc
        }
        guard result.count>header.count else{throw GitFailure(message:L10n.text("Aucun changement sélectionné.", "No changes selected."))}
        return result.joined(separator:"\n")+"\n"
    }
}
struct PartialRequest:Sendable {
    let path:String;let raw:String;let selected:Set<Int>;let action:PartialAction
}
enum GitPartial {
    static func raw(_ repo:String,path:String,staged:Bool)throws->String{
        var args=["--literal-pathspecs","diff","--no-ext-diff","--no-textconv","--color=never"]
        if staged{args.append("--cached")}
        args += ["--",path]
        return try Git.checked(repo,args,read:true)
    }
    static func apply(_ repo:String,request:PartialRequest)throws->GitOutput{
        let fresh=try raw(repo,path:request.path,staged:request.action == .unstage)
        guard fresh==request.raw else{throw GitFailure(message:L10n.text("Le diff a changé depuis votre sélection (autre outil Git). Actualisez avant de recommencer.", "Diff changed since selection (another Git tool). Refresh before retrying."))}
        let patch=try PartialPatch.parse(fresh).make(selection:request.selected,reverse:request.action.reversed)
        let temporary=FileManager.default.temporaryDirectory.appendingPathComponent("gitlane-patch-"+UUID().uuidString+".patch")
        try patch.write(to:temporary,atomically:true,encoding:.utf8)
        defer {try? FileManager.default.removeItem(at:temporary)}
        var args=["apply","--whitespace=nowarn"]
        if request.action.indexOnly{args.append("--cached")}
        let check=Git.run(repo,args+["--check","--",temporary.path])
        guard check.ok else{return check}
        return Git.run(repo,args+["--",temporary.path])
    }
}

