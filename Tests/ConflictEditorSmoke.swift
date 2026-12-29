import Foundation
@main struct ConflictEditorSmoke {
    static func main()throws{
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("Asternod-conflicts-"+UUID().uuidString)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:folder)}
        let repo=folder.resolvingSymlinksInPath().path
        @discardableResult func g(_ a:[String])throws->String{try Git.checked(repo,a)}
        func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
        func check(_ cond:Bool,_ what:String)throws{if !cond{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        func content(_ a:String,_ b:String)->String{([a]+(1...15).map{"context \($0)"}+[b,""]).joined(separator:"\n")}
        let raw="before\n<<<<<<< HEAD\nours\n||||||| base\noriginal\n=======\ntheirs\n>>>>>>> branch\nafter\n"
        let parsed=try ConflictDocument.parse(raw)
        try check(parsed.blocks.count==1 && parsed.blocks[0].base==["original"],"diff3 base parsed")
        let context=parsed.context(for:parsed.blocks[0])
        try check(context.before==["before"] && context.after==["after",""] && context.labelCurrent=="HEAD" && context.labelIncoming=="branch","context and actual source labels preserved")
        let unresolved=parsed.preview([:])
        try check(unresolved.count==3 && unresolved[1].blockID==0 && unresolved[1].lines==nil && unresolved[2].firstLine==nil,"preview hides raw unresolved markers and avoids fabricated line numbers")
        let resolvedPreview=parsed.preview([0:.incoming])
        try check(resolvedPreview[1].lines==["theirs"] && resolvedPreview[2].firstLine==3,"resolved preview has exact output lines and line numbers")
        let pairs=ConflictComparison.align(["left","shared","old","tail"],["right","shared","new","extra","tail"])
        try check(pairs.compactMap(\.current)==[0,1,2,3] && pairs.compactMap(\.incoming)==[0,1,2,3,4],"alignment preserves every selectable line exactly once")
        try check(pairs.contains{$0.same && $0.current==1 && $0.incoming==1} && pairs.contains{$0.same && $0.current==3 && $0.incoming==4},"alignment anchors matching lines without losing indices")
        try check(ConflictComparison.uniqueLineStart(["b","c"],in:"a\nb\nc\n")==2 && ConflictComparison.uniqueLineStart(["a"],in:"a\nb\na\n")==nil,"source line numbers are exact or omitted when ambiguous")

        try check(parsed.assemble([0:.current])=="before\nours\nafter\n","choose current preserves context and final newline")
        try check(parsed.assemble([0:.incoming])=="before\ntheirs\nafter\n","choose incoming")
        try check(parsed.assemble([0:.both])=="before\nours\ntheirs\nafter\n","choose both")
        try check(parsed.assemble([0:.base])=="before\noriginal\nafter\n","choose base")
        let mixedRaw="header\n<<<<<<< HEAD\nours1\nours2\n=======\ntheirs1\ntheirs2\n>>>>>>> branch\nfooter\n"
        let mixed=try ConflictDocument.parse(mixedRaw)
        let lineChoices=ConflictLineSelection(current:[1],incoming:[0])
        let provenance=mixed.blocks[0].output(choice:.unresolved,custom:lineChoices)
        try check(provenance?.map(\.text)==["theirs1","ours2"] && provenance?.map(\.origin)==[.incoming,.current],"mixed result marks each retained line with its exact source")
        try check(mixed.assemble([:],custom:[0:lineChoices])=="header\ntheirs1\nours2\nfooter\n","select independent lines from both sides in deterministic order")
        try check(mixed.assemble([:],custom:[0:ConflictLineSelection()])=="header\nfooter\n","explicit removal of block preserves context")
        let allLines=ConflictLineSelection(block:mixed.blocks[0],choice:.both)
        try check(allLines.lines(in:mixed.blocks[0])==["ours1","theirs1","ours2","theirs2"],"custom line selection retains visual row order")

        var rejected=false
        do{try ConflictDocument.validateResult(raw)}catch{rejected=true}
        try check(rejected,"unresolved markers refuse save")
        rejected=false
        do{_ = try ConflictDocument.parse("<<<<<<< HEAD\nmissing\n")}catch{rejected=true}
        try check(rejected,"incomplete markers refused")
        try g(["init","--initial-branch=main"]);try g(["config","user.name","Fixture"]);try g(["config","user.email","fixture@example.invalid"]);try g(["config","merge.conflictStyle","diff3"])
        try write("script.sh",content("base top","base bottom"));try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:repo+"/script.sh")
        try write("other.txt","unrelated\n");try g(["add","-A"]);try g(["commit","-m","Base"])
        try g(["switch","-c","feature"])
        try write("script.sh",content("feature top","feature bottom"));try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:repo+"/script.sh")
        try g(["add","--","script.sh"]);try g(["commit","-m","Feature"])
        try g(["switch","main"]);try write("script.sh",content("main top","main bottom"));try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:repo+"/script.sh");try g(["add","--","script.sh"]);try g(["commit","-m","Main"])
        let merge=Git.run(repo,["merge","--no-edit","feature"]);try check(!merge.ok,"merge conflict created")
        var stageRejected=false
        do{try GitConflict.validateManualStage(repo,path:"script.sh")}catch{stageRejected=true}
        try check(stageRejected,"manual stage refuses remaining conflict markers")
        let current=try GitConflict.prepare(repo,path:"script.sh")
        try check(current.operation=="merge" && current.document.blocks.count==2 && current.base?.contains("base top")==true && current.current.contains("main top") && current.incoming.contains("feature top"),"three conflict versions and two blocks correct")
        try check(current.wholeFile(.current)==content("main top","main bottom") && current.wholeFile(.incoming)==content("feature top","feature bottom") && current.wholeFile(.base)==content("base top","base bottom"),"complete-file versions are exact Git blobs")
        let chosen=current.document.assemble([0:.current,1:.incoming])
        try check(chosen==content("main top","feature bottom"),"independent choices assemble exact result")
        try write("other.txt","unstaged unrelated\n")
        let result=try GitConflict.apply(repo,resolution:ConflictResolution(snapshot:current,result:chosen))
        let status=try GitSnapshot.load(repo)
        try check(result.ok && status.operation=="merge" && status.conflicts==0 && status.files.contains{$0.path=="script.sh" && $0.staged} && status.files.contains{$0.path=="other.txt" && !$0.staged},"save and stage only conflicted file; merge not continued")
        let perms=(try fm.attributesOfItem(atPath:repo+"/script.sh")[.posixPermissions] as? NSNumber)?.intValue
        try check(perms==0o755,"executable permissions preserved")
        try g(["merge","--abort"]);try g(["restore","--","other.txt"])
        try g(["switch","feature"]);let rebase=Git.run(repo,["rebase","main"]);try check(!rebase.ok,"rebase correctly pauses")
        let rebased=try GitConflict.prepare(repo,path:"script.sh")
        try check(rebased.operation=="rebase" && rebased.current.contains("main top") && rebased.incoming.contains("feature top"),"rebase stage 2 destination, stage 3 replayed commit")
        let edited=rebased.document.assemble([0:.incoming,1:.incoming])
        try write("script.sh",rebased.raw+"external edit\n")
        rejected=false
        do{_ = try GitConflict.apply(repo,resolution:ConflictResolution(snapshot:rebased,result:edited))}catch{rejected=true}
        let unchanged=try String(contentsOfFile:repo+"/script.sh",encoding:.utf8)
        try check(rejected && unchanged.hasSuffix("external edit\n"),"external changes reject stale resolution")
        try write("script.sh",rebased.raw);try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:repo+"/script.sh")
        let refreshed=try GitConflict.prepare(repo,path:"script.sh")
        let finished=try GitConflict.apply(repo,resolution:ConflictResolution(snapshot:refreshed,result:edited))
        let pause=try GitSnapshot.load(repo)
        try check(finished.ok && pause.operation=="rebase" && pause.conflicts==0,"resolution indexes but does not continue rebase")
        try g(["rebase","--continue"])
        let final=try GitSnapshot.load(repo)
        try check(final.operation.isEmpty && final.branch=="feature" && !final.dirty,"explicit continue succeeds")
        print("ALL CONFLICT EDITOR CHECKS PASSED")
    }
}
