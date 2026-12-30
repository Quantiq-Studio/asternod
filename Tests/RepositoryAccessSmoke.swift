import Foundation

@main struct RepositoryAccessSmoke {
    static func main() throws {
        func check(_ condition:Bool,_ label:String)throws{if !condition{throw GitFailure(message:"FAILED: "+label)};print("PASS "+label)}
        let error="fatal: Unable to read current working directory: Operation not permitted"
        let other="fatal: cannot change to '/Users/test/Documents/my repo': Permission denied"
        try check(RepositoryAccessIssue.classify(error) == .denied,"reported working-directory denial recognized")
        try check(RepositoryAccessIssue.classify(other) == .denied,"local repository denial recognized")
        for unrelated in ["git@github.com: Permission denied (publickey).", "fatal: unable to access 'https://github.com/x/y': The requested URL returned error: 403", "fatal: cannot change to '/tmp/gone': No such file or directory", "fatal: not a git repository"] {
            try check(RepositoryAccessIssue.classify(unrelated)==nil,"unrelated failure not treated as folder access: "+unrelated)
        }
        var state=RepositoryAccessRecovery()
        let a="/Users/test/Documents/first",b="/Users/test/Documents/second"
        try check(state.mayRead(a),"initial access allowed")
        state.record(error,for:a)
        try check(!state.mayRead(a) && state.mayRead(b),"only denied repository paused")
        try check(state.mayRead(a,explicitRetry:true) && !state.mayRead(a),"explicit retry itself does not grant permission")
        state.record(other,for:a)
        try check(state.blocked[a]==other && !state.mayRead(a),"repeated denial stays paused")
        state.recovered(a)
        try check(state.mayRead(a) && state.blocked[a]==nil,"successful read clears denial")
        // A stand-in executable verifies initial cwd and exact -C without accessing
        // user repositories or requiring a TCC prompt in CI.
        let fm=FileManager.default
        let tmp=URL(fileURLWithPath:"/private/tmp").appendingPathComponent("asternod-access-"+UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:true)
        defer{try? fm.removeItem(at:tmp)}
        let script=tmp.appendingPathComponent("mock-git")
        try "#!/bin/sh\nprintf '%s\\n' \"$PWD\" \"$1\" \"$2\"\n".write(to:script,atomically:true,encoding:.utf8)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:script.path)
        let output=Git.run(a,["status"],read:true,executable:script.path)
        try check(output.ok && output.trimmed=="/\n-C\n"+a,"Git starts safely and targets exact selected repository")
    }
}
