import Foundation
@main struct PreferencesSmoke{
 static func main()throws{
    let suite="AsternodTestPreferences-"+UUID().uuidString
    let d=UserDefaults(suiteName:suite)!
    defer{d.removePersistentDomain(forName:suite)}
    var count=0
    func check(_ ok:Bool,_ text:String)throws{if !ok{throw NSError(domain:text,code:1)};print("PASS "+text);count+=1}
    d.set(["/fake/repo"],forKey:"repos");d.set("/fake/repo",forKey:"selectedRepo");d.set("dark",forKey:"gitlaneTheme");d.set(1000,forKey:"graphPageSize")
    d.set("Use team conventions",forKey:"commitAIDirective")
    AsternodPreferences.reset(in:d)
    try check(d.string(forKey:"commitAIDirective")=="","reset custom commit guidelines")
    try check(d.string(forKey:"gitlaneTheme")=="system","reset theme")
    try check(d.integer(forKey:"graphPageSize")==250,"reset pagination")
    try check(d.stringArray(forKey:"repos")==["/fake/repo"] && d.string(forKey:"selectedRepo")=="/fake/repo","reset preserves repository selection")
    try check(AsternodPreferences.pageSize(9999)==250 && AsternodPreferences.pageSize(500)==500,"only supported page sizes")
    try check(AsternodPreferences.nextPage(4900,page:1000)==5000,"graph cap")
    try check(AsternodPreferences.localInterval(0)==0 && AsternodPreferences.localInterval(15)==15 && AsternodPreferences.localInterval(-1)==15,"safe local refresh")
    try check(AsternodPreferences.summaryInterval(0)==0 && AsternodPreferences.summaryInterval(300)==300 && AsternodPreferences.summaryInterval(1)==60,"safe summary refresh")
    try check(AsternodPreferences.rowHeight("compact")<AsternodPreferences.rowHeight("normal") && AsternodPreferences.rowHeight("normal")<AsternodPreferences.rowHeight("comfortable"),"density")
    try check(AsternodPreferences.fontSize(-1)==10 && AsternodPreferences.fontSize(100)==18 && AsternodPreferences.fontSize(.nan)==11,"font range")
    print("ALL \(count) PREFERENCE CHECKS PASSED")
 }
}

