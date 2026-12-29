import Foundation

enum AsternodPreferences {
    static let defaultValues:[String:Any]=[
        "asternodUILanguage":"fr","gitlaneTheme":"system","arborDensity":"normal",
        "unifiedGraphRatio":0.65,"unifiedDiffRatio":0.52,
        "graphLaneScale":1.0,"graphAllBranches":true,"graphPageSize":250,
        "graphShowAuthor":true,"graphShowDate":true,"graphShowSHA":true,"graphShowRefs":true,
        "arborLocalBranchesOpen":true,"arborRemoteBranchesOpen":false,
        "arborGeneratedGroup":true,"autoOpenReviewFile":false,
        "diffFontSize":11.0,"diffSideBySide":false,"partialCompareMode":false,"diffLineNumbers":true,
        "arborLocalRefresh":15,"arborSummaryRefresh":60,"arborEditor":"system","arborGitExecutable":"automatic","arborMenuBarExtra":true,
        "commitAIProvider":"off","commitAIOpenAIModel":"gpt-6.1-terra","commitAIOllamaModel":"","commitAILanguage":"English","commitAIConventional":true,"commitAIDirective":"","commitAIClaudeModel":"claude-haiku-5-5","asternodShortcutsV1":""
    ]
    static func reset(in defaults:UserDefaults = .standard) {
        for (key,value) in defaultValues {defaults.set(value,forKey:key)}
    }
    static func pageSize(_ size:Int)->Int{[100,250,500,1000].contains(size) ? size:250}
    static func nextPage(_ current:Int,page:Int)->Int{min(5000,max(0,current)+pageSize(page))}
    static func localInterval(_ seconds:Int)->Int{[0,10,15,30,60,120].contains(seconds) ? seconds:15}
    static func summaryInterval(_ seconds:Int)->Int{[0,30,60,120,300].contains(seconds) ? seconds:60}
    static func rowHeight(_ density:String)->Double{density=="compact" ? 38:density=="comfortable" ? 54:46}
    static func rowPadding(_ density:String)->Double{density=="compact" ? 4:density=="comfortable" ? 10:7}
    static func branchPadding(_ density:String)->Double{density=="compact" ? 4:density=="comfortable" ? 9:6}
    static func fontSize(_ size:Double)->Double{max(10,min(18,size.isFinite ? size:11))}
}

