import Foundation
@main struct ShortcutSmoke{
    static func main()throws{
        func check(_ ok:Bool,_ what:String)throws{if !ok{throw GitFailure(message:"FAILED: "+what)};print("PASS "+what)}
        var c=ShortcutConfiguration()
        try check(c.binding(.palette).label=="⌘K","default palette shortcut")
        try check(c.validationError(.init(key:"o"),for:.palette) != nil,"duplicate command shortcut rejected")
        try check(c.validationError(.init(key:"q"),for:.palette) != nil,"native quit reserved")
        try check(c.validationError(.init(key:"@"),for:.palette) != nil,"only safe keys accepted")
        try c.set(.init(key:"k",modifier:.commandOption),for:.palette)
        let restored=ShortcutConfiguration(raw:c.raw)
        try check(restored.binding(.palette).label=="⌥⌘K" && restored.binding(.refresh).label=="⌘R","custom shortcut persisted without changing defaults")
        try c.set(.init(key:"o",enabled:false),for:.addRepo)
        try c.set(.init(key:"o"),for:.palette)
        try check(!c.binding(.addRepo).enabled && c.binding(.palette).label=="⌘O","disabled shortcut frees combination")
        let persisted=ShortcutConfiguration(raw:c.raw)
        try check(!persisted.binding(.addRepo).enabled && persisted.binding(.palette).label=="⌘O","disabled combination and reassigned action survive reload")
        c.reset()
        try check(c.binding(.palette)==ShortcutAction.palette.defaultBinding && c.binding(.addRepo).enabled,"reset restores defaults")
        try check(ShortcutConfiguration(raw:"broken").binding(.palette).label=="⌘K","invalid storage safely ignored")
        print("ALL SHORTCUT CHECKS PASSED")
    }
}
