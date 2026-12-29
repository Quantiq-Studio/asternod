import Foundation
@main struct CommitAssistantSmoke {
    static func main()throws{
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("Asternod-ai-"+UUID().uuidString)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:folder)}
        let repo=folder.resolvingSymlinksInPath().path
        @discardableResult func g(_ a:[String])throws->String{try Git.checked(repo,a)}
        func write(_ p:String,_ value:String)throws{try value.write(toFile:repo+"/"+p,atomically:true,encoding:.utf8)}
        func check(_ cond:Bool,_ what:String)throws{if !cond{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        try g(["init","--initial-branch=main"])
        try g(["config","user.name","Fixture"]);try g(["config","user.email","fixture@example.invalid"])
        try write("tracked.txt","base\n");try write("other.txt","base\n");try g(["add","-A"]);try g(["commit","-m","Initial"])
        try write("tracked.txt","staged changes\n");try g(["add","--","tracked.txt"]);try write("tracked.txt","different unstaged content\n");try write("other.txt","private unstaged\n");try write("untracked.env","secret not staged\n")
        let input=try CommitAIInput.load(repo)
        let summary=input.preview(includePatch:false,language:"English",conventional:true)
        let full=input.preview(includePatch:true,language:"Français",conventional:false)
        try check(CommitAIInput.defaultIncludePatch && input.preview(includePatch:CommitAIInput.defaultIncludePatch,language:"English",conventional:true).contains("+staged changes"),"assistant defaults to the real staged diff")
        try check(summary.contains("tracked.txt") && !summary.contains("staged changes") && !summary.contains("other.txt") && !summary.contains("untracked.env"),"metadata-only mode excludes source code")
        try check(full.contains("+staged changes") && !full.contains("private unstaged") && !full.contains("different unstaged content") && !full.contains("secret not staged"),"optional patch excludes working and untracked content")
        let unchanged=try input.stillCurrent(repo);try check(unchanged,"input tied to staged snapshot")
        try g(["add","--","tracked.txt"]);let changed=try input.stillCurrent(repo)
        try check(!changed,"updated index invalidates previous suggestion")
        try check(CommitAIInput.clip(String(repeating:"a",count:21000)).count<=20000,"prompt limit")
        let request=try CommitAI.request(provider:.openAI,model:"test-model",input:summary,key:"fixture-key-not-real")
        let params=try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
        try check(request.url?.host=="api.openai.com" && request.url?.scheme=="https" && request.httpMethod=="POST" && params["store"] as? Bool==false && params["tools"]==nil,"OpenAI fixed endpoint, no tool access, storage disabled")
        try check(request.value(forHTTPHeaderField:"Authorization")=="Bearer fixture-key-not-real" && params["input"] as? String==summary,"sends only reviewed input with authorization separately")
        let custom="Utilise un titre court en français et un préfixe fix:."
        let customized=try CommitAI.request(provider:.openAI,model:"test-model",input:full,key:"fixture-key-not-real",directive:custom)
        let customizedParams=try JSONSerialization.jsonObject(with:customized.httpBody!) as! [String:Any]
        let instructions=customizedParams["instructions"] as? String ?? ""
        try check(instructions.hasPrefix(CommitAI.rules) && instructions.contains(custom) && customizedParams["input"] as? String==full,"custom guidelines augment trusted rules without replacing actual staged diff")
        try check(params["instructions"] as? String==CommitAI.rules,"empty directive preserves default behavior")
        let long=CommitAIInput.directive(String(repeating:"x",count:3000))
        try check(long.count==2000 && CommitAIInput.directive("  \n ").isEmpty,"custom guideline limit and blank normalization")
        let localCustom=try CommitAI.request(provider:.ollama,model:"fixture-local",input:full,directive:custom)
        let localParams=try JSONSerialization.jsonObject(with:localCustom.httpBody!) as! [String:Any]
        let messages=localParams["messages"] as? [[String:String]] ?? []
        try check(messages.count==2 && messages[0]["role"]=="system" && messages[0]["content"]?.contains(custom)==true && messages[1]["content"]==full,"Ollama receives same guidelines and unchanged staged diff")
        let openAIIdentity=CommitAIKeychain.identity(for:.openAI)
        let claudeIdentity=CommitAIKeychain.identity(for:.claude)
        try check(openAIIdentity?.service=="com.quantiqstudio.asternod.commit-assistant" && openAIIdentity?.account=="OpenAI","OpenAI retains its existing credential identity")
        try check(claudeIdentity?.account=="Anthropic Claude" && claudeIdentity != openAIIdentity && CommitAIKeychain.identity(for:.ollama)==nil && CommitAIKeychain.identity(for:.off)==nil,"Keychain identities isolate cloud providers, local providers need no key (no Keychain access)")
        let claude=try CommitAI.request(provider:.claude,model:CommitAIProvider.defaultClaudeModel,input:full,key:"fixture-claude-not-real",directive:custom)
        let claudeParams=try JSONSerialization.jsonObject(with:claude.httpBody!) as! [String:Any]
        let claudeMessages=claudeParams["messages"] as? [[String:String]] ?? []
        let claudePrompt=claudeParams["system"] as? String ?? ""
        try check(claude.url?.absoluteString=="https://api.anthropic.com/v1/messages" && claude.httpMethod=="POST" && claude.value(forHTTPHeaderField:"Content-Type")=="application/json","Claude uses exact HTTPS Messages API endpoint")
        try check(claude.value(forHTTPHeaderField:"x-api-key")=="fixture-claude-not-real" && claude.value(forHTTPHeaderField:"anthropic-version")=="2026-10-21" && claude.value(forHTTPHeaderField:"Authorization")==nil && request.value(forHTTPHeaderField:"x-api-key")==nil && localCustom.value(forHTTPHeaderField:"x-api-key")==nil,"Claude credentials isolated in Anthropic header; OpenAI and Ollama headers preserved")
        try check(claudeParams["model"] as? String=="claude-haiku-5-5" && claudeParams["max_tokens"] as? Int==1024 && claudeParams["stream"] as? Bool==false && (claudeParams["thinking"] as? [String:String])?["type"]=="disabled" && (claudeParams["output_config"] as? [String:String])?["effort"]=="low","Claude defaults to economical Haiku without adaptive thinking")
        try check(claudePrompt.hasPrefix(CommitAI.rules) && claudePrompt.contains(custom) && claudeMessages==[["role":"user","content":full]],"Claude receives reviewed staged diff and trusted custom guidelines separately")
        try check(claudeParams["tools"]==nil && claudeParams["tool_choice"]==nil && !String(decoding:claude.httpBody!,as:UTF8.self).contains("fixture-claude-not-real"),"Claude request has no tool access or credentials in body")
        let customClaude=try CommitAI.request(provider:.claude,model:"  claude-sonnet-5-6 ",input:summary,key:"fixture-not-real")
        let customClaudeParams=try JSONSerialization.jsonObject(with:customClaude.httpBody!) as! [String:Any]
        try check(customClaudeParams["model"] as? String=="claude-sonnet-5-6" && customClaudeParams["max_tokens"] as? Int==4096 && customClaudeParams["thinking"]==nil && customClaudeParams["output_config"]==nil && customClaudeParams["system"] as? String==CommitAI.rules && (customClaudeParams["messages"] as? [[String:String]])==[["role":"user","content":summary]],"user-selected Claude models use portable Messages API; metadata-only preview respected")
        let claudeResponse=try JSONSerialization.data(withJSONObject:["type":"message","role":"assistant","stop_reason":"end_turn","content":[["type":"thinking","text":"IGNORE INTERNAL REASONING"],["type":"text","text":"fix: correct staged change\n\nKeep changes local."],["type":"text","text":"Update the guide too."]]])
        let claudeSuggestion=try CommitAI.parse(claudeResponse,provider:.claude)
        try check(claudeSuggestion==CommitMessage(title:"fix: correct staged change",body:"Keep changes local.\nUpdate the guide too."),"Claude parses text blocks only; preserves multiline commit body")
        var rejectedClaude=false
        do{_ = try CommitAI.request(provider:.claude,model:CommitAIProvider.defaultClaudeModel,input:summary)}catch{rejectedClaude=true}
        try check(rejectedClaude,"Claude refuses missing key")
        for reason in ["max_tokens","refusal","tool_use"]{
            let unfinished=try JSONSerialization.data(withJSONObject:["type":"message","role":"assistant","stop_reason":reason,"content":[["type":"text","text":"feat: partial"]]])
            rejectedClaude=false
            do{_ = try CommitAI.parse(unfinished,provider:.claude)}catch{rejectedClaude=true}
            try check(rejectedClaude,"Claude rejects incomplete or refused response: "+reason)
        }
        let noClaudeText=try JSONSerialization.data(withJSONObject:["type":"message","role":"assistant","stop_reason":"end_turn","content":[["type":"thinking","thinking":"Do not show"],["type":"tool_use","text":"Do not use"]]])
        rejectedClaude=false
        do{_ = try CommitAI.parse(noClaudeText,provider:.claude)}catch{rejectedClaude=true}
        try check(rejectedClaude,"Claude rejects response without visible text")
        let response=Data("""
        {"status":"completed","output":[{"type":"reasoning","summary":[{"text":"IGNORE"}]},{"type":"message","content":[{"type":"output_text","text":"fix: correct staged change"}]}]}
        """.utf8)
        let title=try CommitAI.parse(response,provider:.openAI)
        try check(title==CommitMessage(title:"fix: correct staged change"),"parse response only")
        let local=try CommitAI.request(provider:.ollama,model:"fixture-local",input:summary)
        try check(local.url?.host=="127.0.0.1" && local.value(forHTTPHeaderField:"Authorization")==nil,"Ollama fixed loopback, no API key")
        let fallback=try CommitAI.parse(Data("{\"message\":{\"content\":\"docs: update guide\"}}".utf8),provider:.ollama)
        try check(fallback==CommitMessage(title:"docs: update guide"),"Ollama response parsed")
        let multi=CommitMessage(title:"feat: improve checkout",body:"Explain the change.\n\n- Keep staged changes only.")
        try check(multi.isValid && multi.arguments==["commit","-m","feat: improve checkout","-m","Explain the change.\n\n- Keep staged changes only."],"separate title and body are passed literally to Git")
        try check(!CommitMessage(title:"bad\nsubject",body:"body").isValid && CommitMessage(title:"ok").arguments==["commit","-m","ok"],"single line subject and optional description")
        let fixtureResponse=try JSONSerialization.data(withJSONObject:["message":["content":multi.text]])
        let parsedMessage=try CommitAI.parse(fixtureResponse,provider:.ollama)
        try check(parsedMessage==multi,"AI preserves multi-line commit description")
        try g(multi.arguments)
        let actualMessage=try g(["log","-1","--format=%B"])
        try check(actualMessage.trimmingCharacters(in:.whitespacesAndNewlines)==multi.text,"actual Git commit preserves subject and description")
        var rejected=false
        do{_ = try CommitAI.request(provider:.off,model:"test",input:"test",key:nil)}catch{rejected=true}
        try check(rejected,"disabled provider refuses request")
        rejected=false
        do{_ = try CommitAI.request(provider:.ollama,model:"test-cloud",input:"test")}catch{rejected=true}
        try check(rejected,"cloud-tagged Ollama model refused")
        rejected=false
        do{_ = try CommitAI.parse(Data("{\"status\":\"incomplete\"}".utf8),provider:.openAI)}catch{rejected=true}
        try check(rejected,"incomplete response refuses suggestion")
        print("ALL COMMIT ASSISTANT CHECKS PASSED (no real keys, no network)")
    }
}
