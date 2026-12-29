import Foundation
@main struct GitToolingSmoke{
 static func main()throws{
    let fm=FileManager.default,base=URL(fileURLWithPath:"/private/tmp").appendingPathComponent("Asternod-tooling-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    var count=0
    func check(_ cond:Bool,_ label:String)throws{guard cond else{throw GitFailure(message:"FAIL "+label)};print("PASS "+label);count+=1}
    let path=try GitInstallation.resolve().unwrap("Git detected")
    try check(Git.run(base.path,["--version"],read:true,executable:path).ok,"selected executable responds")
    let source=base.appendingPathComponent("source");try fm.createDirectory(at:source,withIntermediateDirectories:true)
    try check(try GitInit.execute(source.path)==source.path,"initialization on empty folder")
    let name=GitConfigField.fields.first{$0.key=="user.name"}!,email=GitConfigField.fields.first{$0.key=="user.email"}!
    let old=try GitConfigStore.direct(name,scope:.local,repo:source.path)
    try GitConfigStore.apply(.init(field:name,scope:.local,repo:source.path,expected:old,value:"Asternod Fixture"))
    try GitConfigStore.apply(.init(field:email,scope:.local,repo:source.path,expected:[],value:"test@example.invalid"))
    let values=try GitConfigStore.load(scope:.local,repo:source.path)
    try check(values[name.key]?.direct==["Asternod Fixture"] && values[email.key]?.direct==["test@example.invalid"],"local identity round trip")
    var rejected=false;do{try GitConfigStore.apply(.init(field:name,scope:.local,repo:source.path,expected:[],value:"wrong"))}catch{rejected=true}
    try check(rejected,"stale config rejected")
    try GitConfigStore.apply(.init(field:name,scope:.local,repo:source.path,expected:["Asternod Fixture"],value:nil))
    try check(try GitConfigStore.direct(name,scope:.local,repo:source.path).isEmpty,"unset local value")
    try GitConfigStore.apply(.init(field:name,scope:.local,repo:source.path,expected:[],value:"Asternod Fixture"))
    _=try Git.checked(source.path,["config","--local","commit.gpgsign","false"])
    _=try Git.checked(source.path,["config","--local","core.hooksPath","/dev/null"])
    try "fixture\n".write(to:source.appendingPathComponent("file.txt"),atomically:true,encoding:.utf8)
    _=try Git.checked(source.path,["add","--","file.txt"]);_=try Git.checked(source.path,["commit","-m","fixture"])
    let plan=try ClonePlan.make(remote:source.path,parent:base.path,name:"cloned with space",branch:"",shallow:false)
    let cloned=try plan.execute()
    try check(URL(fileURLWithPath:cloned).resolvingSymlinksInPath().path==URL(fileURLWithPath:plan.target).resolvingSymlinksInPath().path && fm.fileExists(atPath:cloned+"/file.txt"),"local clone succeeds with spaced name")
    rejected=false;do{_=try plan.execute()}catch{rejected=true};try check(rejected,"refuses existing destination")
    rejected=false;do{_=try ClonePlan.make(remote:source.path,parent:base.path,name:"../outside",branch:"",shallow:false)}catch{rejected=true};try check(rejected,"refuses path traversal")
    for remote in ["ext::touch /tmp/no","https://secret@github.com/org/repo.git","https://github.com/org/repo?token=secret","-c"]{rejected=false;do{_=try ClonePlan.validateRemote(remote)}catch{rejected=true};try check(rejected,"rejects unsafe clone URL")}
    try check(try ClonePlan.validateRemote("git@github.com:org/repo.git")=="git@github.com:org/repo.git","SSH URL supported")
    try check(ClonePlan.suggestedName("git@github.com:org/repo.git")=="repo","suggested name")
    rejected=false;do{_=try GitInit.execute(cloned)}catch{rejected=true};try check(rejected,"init refuses existing repository")
    try check(GitInstallation.resolve(preferred:"/not/a/git")==nil,"missing chosen binary not silently substituted")
    print("ALL \(count) GIT TOOLING CHECKS PASSED")
 }
}
private extension Optional where Wrapped==String{func unwrap(_ message:String)throws->String{guard let self else{throw GitFailure(message:message)};return self}}

