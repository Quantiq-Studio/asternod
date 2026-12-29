import Foundation

enum ChangeKind:String,CaseIterable,Sendable {
    case added="A",modified="M",deleted="D",renamed="R",copied="C",typeChanged="T",untracked="?",conflict="U",other="X"
    init(_ raw:String){self=ChangeKind(rawValue:String(raw.prefix(1))) ?? .other}
    var title:String{switch self{case .added:return L10n.text("Ajouté", "Added");case .modified:return L10n.text("Modifié", "Modified");case .deleted:return L10n.text("Supprimé", "Deleted");case .renamed:return L10n.text("Renommé", "Renamed");case .copied:return L10n.text("Copié", "Copied");case .typeChanged:return L10n.text("Type changé", "Type changed");case .untracked:return L10n.text("Non suivi", "Untracked");case .conflict:return L10n.text("Conflit", "Conflict");case .other:return L10n.text("Autre", "Other")}}
    var plural:String{switch self{case .added:return L10n.text("Ajouts", "Additions");case .modified:return L10n.text("Modifications", "Changes");case .deleted:return L10n.text("Suppressions", "Deletions");case .renamed:return L10n.text("Renommages", "Renames");case .copied:return L10n.text("Copies", "Copies");case .typeChanged:return L10n.text("Types changés", "Type changes");case .untracked:return L10n.text("Non suivis", "Untracked");case .conflict:return L10n.text("Conflits", "Conflicts");case .other:return L10n.text("Autres", "Other")}}
}
struct ReviewFile:Identifiable,Hashable,Sendable {
    let status:String;let path:String;let oldPath:String?
    var additions:Int?=nil;var deletions:Int?=nil;var binary=false
    var id:String{path};var kind:ChangeKind{ChangeKind(status)}
}
struct ReviewStat:Sendable {let adds:Int?;let deletes:Int?;let binary:Bool}
struct ReviewResult:Sendable {
    let files:[ReviewFile];let base:String?;let target:String
    var ahead=0;var behind=0
    var messageBody:String=""
    var added:Int{files.compactMap(\.additions).reduce(0,+)}
    var deleted:Int{files.compactMap(\.deletions).reduce(0,+)}
}
/// Metadata of the immutable last commit of the inspected ref.
struct BranchTip:Equatable,Sendable {
    let hash:String
    let committedAt:Date
    let subject:String
    let author:String
}
enum GitReview {
    static func parseNames(_ raw:String)->[ReviewFile] {
        let f=raw.split(separator:"\0",omittingEmptySubsequences:true).map(String.init)
        var i=0,out:[ReviewFile]=[]
        while i+1<f.count {
            let status=f[i].trimmingCharacters(in:.whitespacesAndNewlines);i+=1
            if status.hasPrefix("R") || status.hasPrefix("C"){
                guard i+1<f.count else{break}
                out.append(ReviewFile(status:status,path:f[i+1],oldPath:f[i]));i+=2
            }else{
                out.append(ReviewFile(status:status,path:f[i],oldPath:nil));i+=1
            }
        }
        return out
    }
    static func parseStats(_ raw:String)->[String:ReviewStat] {
        let f=raw.split(separator:"\0",omittingEmptySubsequences:false).map(String.init)
        var i=0,out:[String:ReviewStat]=[:]
        while i<f.count {
            let fields=f[i].split(separator:"\t",maxSplits:2,omittingEmptySubsequences:false).map(String.init);i+=1
            guard fields.count==3 else{continue}
            let a=Int(fields[0].trimmingCharacters(in:.whitespacesAndNewlines)),d=Int(fields[1]);var path=fields[2]
            if path.isEmpty {guard i+1<f.count else{break};path=f[i+1];i+=2}
            out[path]=ReviewStat(adds:a,deletes:d,binary:fields[0]=="-" && fields[1]=="-")
        }
        return out
    }
    static func combine(_ names:String,_ stats:String)->[ReviewFile] {
        let byPath=parseStats(stats)
        return parseNames(names).map{f in var result=f;if let stat=byPath[f.path]{result.additions=stat.adds;result.deletions=stat.deletes;result.binary=stat.binary};return result}
    }
    static func commit(_ repo:String, _ hash:String)throws->ReviewResult{
        let full=try Git.checked(repo,["rev-parse","--verify",hash+"^{commit}"],read:true).trimmingCharacters(in:.whitespacesAndNewlines)
        let parent=Git.read(repo,["rev-parse","--verify",full+"^1"])
        let args=["show","--format=","--diff-merges=first-parent","--no-ext-diff","--no-textconv","--color=never","--find-renames"]
        let names=try Git.checked(repo,args+["--name-status","-z",full,"--"],read:true)
        let stats=try Git.checked(repo,args+["--numstat","-z",full,"--"],read:true)
        let body=try Git.checked(repo,["show","-s","--format=%b",full,"--"],read:true).trimmingCharacters(in:.whitespacesAndNewlines)
        return ReviewResult(files:combine(names,stats),base:parent.ok ? parent.trimmed:nil,target:full,messageBody:body)
    }
    static func branchTip(_ repo:String,_ branch:GitBranch)throws->BranchTip {
        let ref=(branch.remote ? "refs/remotes/":"refs/heads/")+branch.name
        let raw=try Git.checked(repo,["show","-s","--format=%H%x1f%ct%x1f%s%x1f%an",ref+"^{commit}","--"],read:true)
        let fields=raw.trimmingCharacters(in:.newlines).split(separator:"\u{1F}",maxSplits:3,omittingEmptySubsequences:false).map(String.init)
        guard fields.count==4,(fields[0].count==40 || fields[0].count==64),fields[0].allSatisfy(\.isHexDigit),let timestamp=Double(fields[1]) else{
            throw GitFailure(message:L10n.text("Date du dernier commit indisponible.", "Last commit date unavailable."))
        }
        return BranchTip(hash:fields[0],committedAt:Date(timeIntervalSince1970:timestamp),subject:fields[2],author:fields[3])
    }
    static func branch(_ repo:String, _ branch:GitBranch,tip:BranchTip?=nil)throws->ReviewResult {
        let resolved:BranchTip
        if let tip{resolved=tip}else{resolved=try branchTip(repo,branch)}
        let target=resolved.hash
        let head=try Git.checked(repo,["rev-parse","--verify","HEAD^{commit}"],read:true).trimmingCharacters(in:.whitespacesAndNewlines)
        let common=["diff","--no-ext-diff","--no-textconv","--color=never","--find-renames"]
        let names=try Git.checked(repo,common+["--name-status","-z",head,target,"--"],read:true)
        let stats=try Git.checked(repo,common+["--numstat","-z",head,target,"--"],read:true)
        let counts=Git.read(repo,["rev-list","--left-right","--count",head+"..."+target]).trimmed.split(whereSeparator:{$0.isWhitespace})
        return ReviewResult(files:combine(names,stats),base:head,target:target,ahead:counts.count==2 ? Int(counts[1]) ?? 0:0,behind:counts.count==2 ? Int(counts[0]) ?? 0:0)
    }
    static func file(_ repo:String,review:ReviewResult,file:ReviewFile,branch:Bool)throws->String{
        let options=["--patch","--no-ext-diff","--no-textconv","--color=never","--find-renames"]
        let paths=[file.path]+(file.oldPath.map{[$0]} ?? [])
        if branch,let base=review.base {return try Git.checked(repo,["--literal-pathspecs","diff"]+options+[base,review.target,"--"]+paths,read:true)}
        return try Git.checked(repo,["--literal-pathspecs","show","--format=","--diff-merges=first-parent"]+options+[review.target,"--"]+paths,read:true)
    }
}

struct ReviewDiffLine:Identifiable,Sendable {
    let id:Int;let old:String;let new:String;let text:String
    var addition:Bool{!new.isEmpty && old.isEmpty};var deletion:Bool{!old.isEmpty && new.isEmpty}
    var context:Bool{!old.isEmpty && !new.isEmpty}
    var selectable:Bool{addition || deletion || context}
}
/// Selection of actual content lines, not diff headers or missing-newline markers.
enum ReviewSelectionScope:Sendable { case unified,before,after }
struct ReviewLineSelection:Sendable {
    private(set) var ids:Set<Int>=[]
    private var anchor:Int?
    mutating func clear(){ids=[];anchor=nil}
    mutating func replace(with lines:[ReviewDiffLine]){
        ids=Set(lines.filter(\.selectable).map(\.id));anchor=nil
    }
    mutating func click(_ id:Int,in lines:[ReviewDiffLine],scope:ReviewSelectionScope = .unified,extend:Bool=false,toggle:Bool=false){
        let candidates=lines.filter { line in
            line.selectable && (scope == .unified || (scope == .before && !line.old.isEmpty) || (scope == .after && !line.new.isEmpty))
        }.map(\.id)
        guard let end=candidates.firstIndex(of:id) else{return}
        if extend,let anchor,let start=candidates.firstIndex(of:anchor){
            let span=Set(candidates[min(start,end)...max(start,end)])
            if toggle{ids.formUnion(span)}else{ids=span}
        }else{
            if toggle{if ids.contains(id){ids.remove(id)}else{ids.insert(id)}}else{ids=[id]}
            anchor=id
        }
    }
    func copyText(from lines:[ReviewDiffLine],withMarkers:Bool=false,only override:Set<Int>?=nil)->String {
        let copyIDs=override ?? ids
        // Preserve patch/source order, exact whitespace and blank lines; exclude headers.
        return lines.filter{$0.selectable && copyIDs.contains($0.id)}.map{withMarkers ? $0.text:String($0.text.dropFirst())}.joined(separator:"\n")
    }
}
struct ReviewDiffPair:Identifiable,Sendable {
    let id:Int;let left:ReviewDiffLine?;let right:ReviewDiffLine?;let header:String?
}
enum ReviewDiff{
    static func lines(_ raw:String)->[ReviewDiffLine]{
        let rx=try? NSRegularExpression(pattern:"^@@ -([0-9]+)(?:,[0-9]+)? \\+([0-9]+)(?:,[0-9]+)? @@")
        var a=0,b=0,inHunk=false
        let parsed=raw.components(separatedBy:"\n").enumerated().map {i,line -> ReviewDiffLine in
            var old="",new=""
            if line.hasPrefix("@@"){if let rx,let m=rx.firstMatch(in:line,range:NSRange(line.startIndex...,in:line)),let x=Range(m.range(at:1),in:line),let y=Range(m.range(at:2),in:line){a=Int(line[x]) ?? 0;b=Int(line[y]) ?? 0;inHunk=true}else{inHunk=false}}
            else if line.hasPrefix("diff --git"){inHunk=false}
            else if inHunk {if line.hasPrefix("+"){new=String(b);b+=1}else if line.hasPrefix("-"){old=String(a);a+=1}else if line.hasPrefix(" "){old=String(a);new=String(b);a+=1;b+=1}}
            return ReviewDiffLine(id:i,old:old,new:new,text:line)
        }
        // The surrounding file inspector already presents the file name/status.
        // Keep metadata for rename-only/mode-only patches, but show hunks immediately for textual patches.
        guard parsed.contains(where:{$0.addition || $0.deletion || $0.context}) else{return parsed}
        return parsed.filter{!$0.old.isEmpty || !$0.new.isEmpty || $0.text.hasPrefix("@@") || $0.text.hasPrefix("\\ No newline")}
    }
    static func pairs(_ source:[ReviewDiffLine])->[ReviewDiffPair]{
        var output:[ReviewDiffPair]=[];var i=0
        while i<source.count{
            let l=source[i]
            if l.deletion || l.addition{
                var a:[ReviewDiffLine]=[],b:[ReviewDiffLine]=[]
                while i<source.count && (source[i].addition || source[i].deletion){if source[i].deletion{a.append(source[i])}else{b.append(source[i])};i+=1}
                for n in 0..<max(a.count,b.count){output.append(ReviewDiffPair(id:output.count,left:n<a.count ? a[n]:nil,right:n<b.count ? b[n]:nil,header:nil))}
                continue
            }
            output.append(ReviewDiffPair(id:output.count,left:l.context ? l:nil,right:l.context ? l:nil,header:l.context ? nil:l.text));i+=1
        }
        return output
    }
}


/// Prepared once for a displayed diff, rather than parsing again on every
/// SwiftUI invalidation (typing a commit, changing font size or polling).
struct ReviewDiffPresentation:Sendable {
    struct Key:Equatable,Sendable {
        let raw:String
        let sideBySide:Bool
    }
    let key:Key
    let binary:Bool
    let lines:[ReviewDiffLine]
    let pairs:[ReviewDiffPair]
    let additions:Int
    let deletions:Int
    let hasTextChanges:Bool
    static func prepare(_ key:Key,reusing previous:ReviewDiffPresentation?=nil)->ReviewDiffPresentation {
        let same=previous?.key.raw==key.raw ? previous:nil
        let binary=same?.binary ?? DiffExplanation.isBinary(key.raw)
        let lines=same?.lines ?? (binary ? []:ReviewDiff.lines(key.raw))
        let additions=same?.additions ?? lines.reduce(0){$0+($1.addition ? 1:0)}
        let deletions=same?.deletions ?? lines.reduce(0){$0+($1.deletion ? 1:0)}
        let changes=same?.hasTextChanges ?? lines.contains{$0.addition || $0.deletion || $0.context}
        let pairs=key.sideBySide && changes ? (same?.key.sideBySide==true ? same!.pairs:ReviewDiff.pairs(lines)):[]
        return ReviewDiffPresentation(key:key,binary:binary,lines:lines,pairs:pairs,additions:additions,deletions:deletions,hasTextChanges:changes)
    }
}
