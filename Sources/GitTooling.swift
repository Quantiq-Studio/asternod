import Foundation

enum GitConfigScope:String,CaseIterable,Sendable{case global="global",local="local"
    var title:String{self == .global ? "Global (mon Mac)":"Local (ce dépôt)"}
}
struct GitConfigField:Identifiable,Sendable {
    let key:String;let title:String;let detail:String;let options:[String]?
    var id:String{key}
    static let fields:[GitConfigField]=[
        .init(key:"user.name",title:"Nom",detail:"Auteur des prochains commits.",options:nil),
        .init(key:"user.email",title:"Adresse e-mail",detail:"Adresse inscrite dans les nouveaux commits.",options:nil),
        .init(key:"init.defaultBranch",title:"Branche initiale",detail:"Nom lors de l’initialisation d’un dépôt.",options:nil),
        .init(key:"pull.rebase",title:"Pull par défaut",detail:"Préférence de Git en ligne de commande ; Asternod garde ses choix explicites.",options:["false","true","merges","interactive"]),
        .init(key:"fetch.prune",title:"Nettoyer les références distantes",detail:"Git retire les références distantes devenues obsolètes pendant Fetch.",options:["true","false"]),
        .init(key:"push.default",title:"Push par défaut",detail:"Préférence de Git en ligne de commande ; Asternod pousse une branche explicite.",options:["simple","current","upstream","nothing"]),
        .init(key:"core.autocrlf",title:"Fins de ligne",detail:"Conversion des fins de ligne lors des opérations Git.",options:["false","input","true"])
    ]
}
struct GitConfigValue:Sendable{let direct:[String];let effective:String?}
struct GitConfigChange:Sendable,Identifiable {let id=UUID();let field:GitConfigField;let scope:GitConfigScope;let repo:String;let expected:[String];let value:String?}
enum GitConfigStore{
    static func direct(_ field:GitConfigField,scope:GitConfigScope,repo:String)throws->[String]{
        let result=Git.read(repo,["config","--"+scope.rawValue,"--null","--get-all",field.key])
        if result.status==1{return []}
        guard result.ok else{throw GitFailure(message:result.trimmed)}
        return result.text.split(separator:"\0",omittingEmptySubsequences:false).dropLast().map(String.init)
    }
    static func load(scope:GitConfigScope,repo:String)throws->[String:GitConfigValue]{
        if scope == .local && Git.topLevel(repo)==nil{throw GitFailure(message:"Sélectionnez un dépôt local valide.")}
        var values:[String:GitConfigValue]=[:]
        for field in GitConfigField.fields {
            let raw=try direct(field,scope:scope,repo:repo)
            let effective=Git.read(repo,["config","--get",field.key])
            values[field.key]=GitConfigValue(direct:raw,effective:effective.ok ? effective.trimmed:nil)
        }
        return values
    }
    static func validate(_ value:String,field:GitConfigField,repo:String)throws{
        guard !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,!value.contains("\n"),!value.contains("\r"),!value.contains("\0"),value.count<512 else{throw GitFailure(message:"Valeur vide ou invalide.")}
        if let choices=field.options,!choices.contains(value){throw GitFailure(message:"Choisissez une valeur proposée.")}
        if field.key=="init.defaultBranch"{guard !value.hasPrefix("-"),value != "@",Git.read(repo,["check-ref-format","--branch",value]).ok else{throw GitFailure(message:"Nom de branche invalide.")}}
    }
    static func apply(_ request:GitConfigChange)throws {
        guard GitConfigField.fields.contains(where:{$0.key==request.field.key}) else{throw GitFailure(message:"Ce réglage n’est pas éditable.")}
        if request.scope == .local{guard Git.topLevel(request.repo)==request.repo else{throw GitFailure(message:"Le dépôt a changé.")}}
        let actual=try direct(request.field,scope:request.scope,repo:request.repo)
        guard actual==request.expected else{throw GitFailure(message:"La configuration a changé dans un autre outil. Relisez-la avant d’enregistrer.")}
        let args=["config","--"+request.scope.rawValue]
        if let value=request.value{
            try validate(value,field:request.field,repo:request.repo)
            _ = try Git.checked(request.repo,args+["--replace-all",request.field.key,value])
        }else if !actual.isEmpty{_ = try Git.checked(request.repo,args+["--unset-all",request.field.key])}
        let saved=try direct(request.field,scope:request.scope,repo:request.repo)
        guard saved == (request.value.map{[$0]} ?? []) else{throw GitFailure(message:"La nouvelle valeur n’a pas pu être vérifiée.")}
    }
}
struct ClonePlan:Sendable{
    let remote:String;let parent:String;let name:String;let branch:String;let shallow:Bool
    var target:String{URL(fileURLWithPath:parent,isDirectory:true).appendingPathComponent(name).path}
    static func suggestedName(_ url:String)->String{
        let last=url.trimmingCharacters(in:.whitespacesAndNewlines).trimmingCharacters(in:CharacterSet(charactersIn:"/")).split(separator:"/").last.map(String.init) ?? ""
        let item=last.split(separator:":").last.map(String.init) ?? last
        return item.hasSuffix(".git") ? String(item.dropLast(4)):item
    }
    static func validateRemote(_ input:String)throws->String{
        let remote=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !remote.isEmpty,!remote.hasPrefix("-"),!remote.contains("\n"),!remote.contains("\r"),!remote.contains("\0") else{throw GitFailure(message:"Adresse de dépôt invalide.")}
        if remote.hasPrefix("/") {return remote}
        if remote.hasPrefix("https://") || remote.hasPrefix("ssh://") || remote.hasPrefix("file://"){
            guard let url=URLComponents(string:remote),url.password==nil,url.query==nil,url.fragment==nil else{throw GitFailure(message:"Utilisez une adresse sans jeton ni mot de passe.")}
            if url.scheme=="https"{guard url.user==nil,url.host != nil else{throw GitFailure(message:"Utilisez l’URL HTTPS publique du dépôt, sans identifiants.")}}
            if url.scheme=="ssh"{guard url.host != nil else{throw GitFailure(message:"Adresse SSH invalide.")}}
            if url.scheme=="file"{guard url.host==nil || url.host=="" || url.host=="localhost" else{throw GitFailure(message:"Seuls les chemins locaux sont autorisés pour file://.")}}
            return remote
        }
        let rx=try NSRegularExpression(pattern:"^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+:[^\\r\\n]+$")
        if rx.firstMatch(in:remote,range:NSRange(remote.startIndex...,in:remote)) != nil{return remote}
        throw GitFailure(message:"Utilisez une URL HTTPS, SSH ou le chemin absolu d’un dépôt local.")
    }
    static func make(remote:String,parent:String,name:String,branch:String,shallow:Bool)throws->ClonePlan{
        let address=try validateRemote(remote)
        let n=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !n.isEmpty,n != ".",n != "..",!n.contains("/"),!n.contains("\0"),!n.contains("\n"),!n.contains("\r"),!n.hasPrefix("-"),n.lowercased() != ".git" else{throw GitFailure(message:"Choisissez un nom de dossier valide.")}
        let root=URL(fileURLWithPath:parent,isDirectory:true).resolvingSymlinksInPath().standardizedFileURL.path
        var isDirectory:ObjCBool=false
        guard FileManager.default.fileExists(atPath:root,isDirectory:&isDirectory),isDirectory.boolValue,FileManager.default.isWritableFile(atPath:root) else{throw GitFailure(message:"Choisissez un dossier destination accessible.")}
        let b=branch.trimmingCharacters(in:.whitespacesAndNewlines)
        if !b.isEmpty{guard !b.hasPrefix("-"),!b.contains("\n"),!b.contains("\r"),!b.contains("\0") else{throw GitFailure(message:"Nom de branche invalide.")}}
        let plan=ClonePlan(remote:address,parent:root,name:n,branch:b,shallow:shallow)
        guard !FileManager.default.fileExists(atPath:plan.target), (try? FileManager.default.destinationOfSymbolicLink(atPath:plan.target)) == nil else{throw GitFailure(message:"Le dossier destination existe déjà ; Asternod ne l’écrasera pas.")}
        return plan
    }
    func execute()throws->String{
        _ = try Self.make(remote:remote,parent:parent,name:name,branch:branch,shallow:shallow)
        var args=["-c","protocol.ext.allow=never","clone","--progress"]
        if !branch.isEmpty{args += ["--branch",branch]}
        if shallow{args += ["--depth","1"]}
        args += ["--",remote,target]
        _ = try Git.checked(parent,args)
        guard let actual=Git.topLevel(target),URL(fileURLWithPath:actual).resolvingSymlinksInPath().standardizedFileURL.path==URL(fileURLWithPath:target).resolvingSymlinksInPath().standardizedFileURL.path else{throw GitFailure(message:"Clonage terminé, mais le dépôt n’a pas été vérifié.")}
        return actual
    }
}
enum GitInit{
    static func execute(_ path:String)throws->String{
        let root=URL(fileURLWithPath:path,isDirectory:true).resolvingSymlinksInPath().standardizedFileURL.path
        guard Git.topLevel(root)==nil,!FileManager.default.fileExists(atPath:root+"/.git") else{throw GitFailure(message:"Ce dossier appartient déjà à un dépôt Git.")}
        _ = try Git.checked(root,["init"])
        guard let actual=Git.topLevel(root),URL(fileURLWithPath:actual).resolvingSymlinksInPath().standardizedFileURL.path==root else{throw GitFailure(message:"Dépôt non vérifié.")}
        return actual
    }
}
enum GitInstaller{
    static func brewInstall()throws->String{
        guard let brew=GitInstallation.brew else{throw GitFailure(message:"Homebrew n'est pas installé. Utilisez les outils Apple.")}
        let p=Process();p.executableURL=URL(fileURLWithPath:brew);p.arguments=["install","git"];p.standardInput=FileHandle.nullDevice
        let output=Pipe();p.standardOutput=output;p.standardError=output
        var env=ProcessInfo.processInfo.environment;env["PATH"]="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:"+(env["PATH"] ?? "");p.environment=env
        try p.run();let data=output.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
        let text=String(decoding:data,as:UTF8.self)
        guard p.terminationStatus==0,GitInstallation.resolve(preferred:"automatic") != nil else{throw GitFailure(message:String(text.suffix(6000)))}
        return text
    }
    static func requestAppleTools()throws{
        let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/xcode-select");p.arguments=["--install"];try p.run()
    }
}

