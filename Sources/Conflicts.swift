import Foundation

enum ConflictChoice:String,CaseIterable,Identifiable,Sendable {
    case unresolved,current,incoming,both,base
    var id:String{rawValue}
    var title:String{switch self{case .unresolved:return "À résoudre";case .current:return "Garder actuel";case .incoming:return "Garder entrant";case .both:return "Les deux";case .base:return "Base commune"}}
}
struct ConflictBlock:Identifiable,Sendable {
    let id:Int
    let current:[String]
    let base:[String]?
    let incoming:[String]
    let original:[String]
    func lines(choice:ConflictChoice)->[String] {
        switch choice{case .unresolved:return original;case .current:return current;case .incoming:return incoming;case .both:return current+incoming;case .base:return base ?? original}
    }
}
struct ConflictLineSelection:Equatable,Sendable {
    var current:Set<Int>
    var incoming:Set<Int>
    init(current:Set<Int>=[],incoming:Set<Int>=[]){self.current=current;self.incoming=incoming}
    init(block:ConflictBlock,choice:ConflictChoice){
        current=choice == .current || choice == .both ? Set(block.current.indices):[]
        incoming=choice == .incoming || choice == .both ? Set(block.incoming.indices):[]
    }
    func lines(in block:ConflictBlock)->[String]{
        orderedOutput(in:block).map(\.text)
    }
}
enum ConflictFileChoice:String,Sendable {case current,incoming,base
    var title:String{switch self{case .current:return "Fichier actuel";case .incoming:return "Fichier entrant";case .base:return "Fichier de base"}}
}
enum ConflictSegment:Sendable {case context([String]);case block(ConflictBlock)}
struct ConflictDocument:Sendable {
    let segments:[ConflictSegment]
    var blocks:[ConflictBlock]{segments.compactMap{if case .block(let b)=$0{return b};return nil}}
    static func marker(_ line:String,_ char:Character)->Int? {
        let n=line.prefix(while:{$0==char}).count
        guard n>=7 else{return nil}
        let rest=line.dropFirst(n)
        guard rest.isEmpty || rest.first?.isWhitespace==true else{return nil}
        return n
    }
    static func hasMarker(_ line:String)->Bool { ["<","|","=",">"].contains{ marker(line,Character($0)) != nil } }
    static func parse(_ raw:String)throws->ConflictDocument {
        let lines=raw.components(separatedBy:"\n")
        var segments:[ConflictSegment]=[],context:[String]=[],i=0,n=0
        while i<lines.count{
            let line=lines[i]
            guard let width=marker(line,"<") else{
                guard !hasMarker(line) else{throw GitFailure(message:"Marqueur de conflit isolé ou inhabituel : utilisez l’éditeur externe.")}
                context.append(line);i+=1;continue
            }
            if !context.isEmpty{segments.append(.context(context));context=[]}
            let start=i;i+=1
            var ours:[String]=[],base:[String]?=nil,theirs:[String]=[]
            while i<lines.count && marker(lines[i],"|") != width && marker(lines[i],"=") != width{
                guard !hasMarker(lines[i]) else{throw GitFailure(message:"Conflit imbriqué ou marqueur inhabituel.")}
                ours.append(lines[i]);i+=1
            }
            if i<lines.count,marker(lines[i],"|")==width{
                i+=1;base=[]
                while i<lines.count && marker(lines[i],"=") != width{
                    guard !hasMarker(lines[i]) else{throw GitFailure(message:"Conflit imbriqué dans la base.")}
                    base?.append(lines[i]);i+=1
                }
            }
            guard i<lines.count,marker(lines[i],"=")==width else{throw GitFailure(message:"Séparateur de conflit manquant.")}
            i+=1
            while i<lines.count && marker(lines[i],">") != width {
                guard !hasMarker(lines[i]) else{throw GitFailure(message:"Conflit imbriqué ou marqueur inhabituel.")}
                theirs.append(lines[i]);i+=1
            }
            guard i<lines.count,marker(lines[i],">")==width else{throw GitFailure(message:"Marqueur final manquant.")}
            let block=ConflictBlock(id:n,current:ours,base:base,incoming:theirs,original:Array(lines[start...i]))
            segments.append(.block(block));n+=1;i+=1
        }
        if !context.isEmpty{segments.append(.context(context))}
        return ConflictDocument(segments:segments)
    }
    func assemble(_ choices:[Int:ConflictChoice],custom:[Int:ConflictLineSelection]=[:])->String {
        segments.flatMap{segment in switch segment{case .context(let lines):return lines;case .block(let b):return custom[b.id]?.lines(in:b) ?? b.lines(choice:choices[b.id] ?? .unresolved)}}.joined(separator:"\n")
    }
    static func validateResult(_ text:String)throws{
        guard text.utf8.count<=500_000,!text.contains("\0"),!text.components(separatedBy:"\n").contains(where:hasMarker) else{throw GitFailure(message:"Le résultat contient encore des marqueurs de conflit ou dépasse la limite de taille.")}
    }
}
struct ConflictSnapshot:Sendable {
    let repo:String
    let file:GitFile
    let branch:String
    let head:String
    let operation:String
    let index:String
    let fingerprint:String
    let permissions:UInt16
    let raw:String
    let document:ConflictDocument
    let base:String?
    let current:String
    let incoming:String
    func wholeFile(_ choice:ConflictFileChoice)->String?{
        switch choice{case .current:return current;case .incoming:return incoming;case .base:return base}
    }
}
struct ConflictResolution:Sendable {let snapshot:ConflictSnapshot;let result:String}
enum GitConflict {
    static func validateManualStage(_ repo:String,path:String)throws{
        let url=try GitDiscard.safeURL(repo,path)
        guard let attrs=try? FileManager.default.attributesOfItem(atPath:url.path),
            attrs[.type] as? FileAttributeType == .typeRegular else{return}
        guard ((attrs[.size] as? NSNumber)?.intValue ?? Int.max)<=500_000 else{throw GitFailure(message:"Fichier en conflit trop volumineux pour la vérification des marqueurs. Utilisez Git dans votre éditeur externe.")}
        let bytes=try Data(contentsOf:url)
        guard let text=String(data:bytes,encoding:.utf8),!text.contains("\0") else{return}
        guard !text.components(separatedBy:"\n").contains(where:ConflictDocument.hasMarker) else{throw GitFailure(message:"Des marqueurs de conflit restent présents. Résolvez le fichier avant de l’indexer.")}
    }

    static func prepare(_ repo:String,path:String)throws->ConflictSnapshot{
        let snap=try GitSnapshot.load(repo)
        guard let file=snap.files.first(where:{$0.path==path}),["UU","AA"].contains(file.code),file.oldPath==nil else{throw GitFailure(message:"Cet éditeur prend en charge les conflits textuels avec deux versions présentes. Les suppressions, renommages ou autres types nécessitent l’éditeur externe.")}
        let url=try GitDiscard.safeURL(repo,path)
        let attrs=try FileManager.default.attributesOfItem(atPath:url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,((attrs[.size] as? NSNumber)?.intValue ?? Int.max)<=500_000,let perms=attrs[.posixPermissions] as? NSNumber else{throw GitFailure(message:"Fichier spécial ou trop volumineux. Utilisez l’éditeur externe.")}
        // A whole-file choice must not recompress or re-encode a filtered worktree file.
        let attributes=try Git.checked(repo,["--literal-pathspecs","check-attr","-z","filter","working-tree-encoding","--",path],read:true).components(separatedBy:"\0")
        for i in stride(from:0,to:max(0,attributes.count-2),by:3){
            guard ["unspecified","unset"].contains(attributes[i+2]) else{throw GitFailure(message:"Filtre Git ou encodage de travail personnalisé : utilisez l’éditeur externe.")}
        }
        let index=try Git.checked(repo,["--literal-pathspecs","ls-files","-u","-z","--",path],read:true)
        var blobs:[Int:(String,String)]=[:]
        for field in index.split(separator:"\0"){
            let fields=field.split(separator:"\t",maxSplits:1)
            guard fields.count==2,String(fields[1])==path else{throw GitFailure(message:"L’index des conflits a changé.")}
            let values=fields[0].split(separator:" ")
            guard values.count==3,let stage=Int(values[2]),GitSafety.isOID(String(values[1])),["100644","100755"].contains(String(values[0])) else{throw GitFailure(message:"Conflit de type/mode non pris en charge.")}
            blobs[stage]=(String(values[0]),String(values[1]))
        }
        guard let ours=blobs[2],let theirs=blobs[3],ours.0==theirs.0 else{throw GitFailure(message:"Le conflit comporte une suppression ou un changement de mode. Utilisez l’éditeur externe.")}
        func readBlob(_ oid:String)throws->String{
            let size=try Git.checked(repo,["cat-file","-s",oid],read:true)
            guard let n=Int(size.trimmingCharacters(in:.whitespacesAndNewlines)),n<=500_000 else{throw GitFailure(message:"Version trop volumineuse.")}
            let text=try Git.checked(repo,["cat-file","blob",oid],read:true)
            guard !text.contains("\0"),!text.contains("\u{FFFD}") else{throw GitFailure(message:"Fichier binaire ou encodage non pris en charge.")}
            return text
        }
        let fingerprint=try GitDiscard.fingerprint(repo,path)
        let data=try Data(contentsOf:url)
        guard data.count<=500_000,let raw=String(data:data,encoding:.utf8),!raw.contains("\0") else{throw GitFailure(message:"Fichier binaire, encodage non UTF-8 ou trop volumineux.")}
        let base=try blobs[1].map{try readBlob($0.1)}
        let current=try readBlob(ours.1),incoming=try readBlob(theirs.1)
        let document=try ConflictDocument.parse(raw)
        let now=try GitSnapshot.load(repo)
        let currentIndex=try Git.checked(repo,["--literal-pathspecs","ls-files","-u","-z","--",path],read:true)
        let actualFingerprint=try GitDiscard.fingerprint(repo,path)
        guard snap.branch==now.branch,snap.head==now.head,snap.operation==now.operation,index==currentIndex,fingerprint==actualFingerprint else{throw GitFailure(message:"Le conflit a changé depuis sa lecture. Réouvrez l’éditeur.")}
        return ConflictSnapshot(repo:repo,file:file,branch:snap.branch,head:snap.head,operation:snap.operation,index:index,fingerprint:fingerprint,permissions:perms.uint16Value,raw:raw,document:document,base:base,current:current,incoming:incoming)
    }
    static func apply(_ repo:String,resolution:ConflictResolution)throws->GitOutput{
        let old=resolution.snapshot
        guard old.repo==repo else{throw GitFailure(message:"Dépôt différent.")}
        try ConflictDocument.validateResult(resolution.result)
        let fresh=try prepare(repo,path:old.file.path)
        guard fresh.branch==old.branch,fresh.head==old.head,fresh.operation==old.operation,fresh.index==old.index,fresh.fingerprint==old.fingerprint else{throw GitFailure(message:"Le conflit a changé dans un autre outil. Aucun fichier n’a été modifié.")}
        let url=try GitDiscard.safeURL(repo,old.file.path)
        try Data(resolution.result.utf8).write(to:url,options:.atomic)
        do{try FileManager.default.setAttributes([.posixPermissions:NSNumber(value:old.permissions)],ofItemAtPath:url.path)}
        catch{throw GitFailure(message:"Le résultat a été enregistré, mais les permissions n’ont pas pu être rétablies. Vérifiez le fichier avant de l’indexer.")}
        let afterIndex=try Git.checked(repo,["--literal-pathspecs","ls-files","-u","-z","--",old.file.path],read:true)
        let actualData=try Data(contentsOf:url)
        guard afterIndex==old.index,actualData==Data(resolution.result.utf8) else{throw GitFailure(message:"Le fichier ou l’index a changé après l’enregistrement. Aucune indexation effectuée. Vérifiez le résultat dans Git.")}
        let staged=Git.run(repo,["--literal-pathspecs","add","--",old.file.path])
        if !staged.ok{return GitOutput(status:staged.status,text:"Résultat écrit, mais indexation échouée. Vérifiez le fichier avant de continuer.\n"+staged.text)}
        return GitOutput(status:0,text:"Fichier résolu et indexé. L’opération Git reste en cours.")
    }
}
