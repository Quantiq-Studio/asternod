import Foundation

@main struct OnboardingSmoke {
    static func main()throws {
        let suite="AsternodOnboardingSmoke-"+UUID().uuidString
        guard let defaults=UserDefaults(suiteName:suite) else{
            throw NSError(domain:"onboarding",code:1,userInfo:nil)
        }
        defer{defaults.removePersistentDomain(forName:suite)}
        func reset(){defaults.removePersistentDomain(forName:suite)}
        func check(_ condition:Bool,_ what:String)throws {
            guard condition else{throw NSError(domain:"FAILED: "+what,code:1,userInfo:nil)}
            print("PASS "+what)
        }
        try check(OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"fresh first-launch preferences start the wizard")
        try check(defaults.object(forKey:OnboardingState.storageKey)==nil,"first-launch gate does not write preferences")
        defaults.register(defaults:["arborDensity":"normal","commitAIProvider":"off"])
        try check(OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"registered defaults are not treated as an existing installation")
        defaults.set([],forKey:"repos")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"existing empty repository list does not force wizard")
        reset()
        defaults.set(["/fake/project"],forKey:"repos")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"existing repository workflow preserved")
        reset()
        defaults.set("/fake/project",forKey:"selectedRepo")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"existing selected repository preserved")
        reset()
        defaults.set("automatic",forKey:"arborGitExecutable")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"existing Git settings preserve installation")
        reset()
        defaults.set("off",forKey:"commitAIProvider")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"existing optional AI settings preserve installation")
        reset()
        defaults.set(false,forKey:"autoOpenReviewFile")
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"explicit existing presentation setting protects legacy installation")
        reset()
        defaults.set("team",forKey:"unrelatedPreference")
        try check(OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"unrelated defaults do not suppress onboarding")
        OnboardingState.record(.skipped,defaults:defaults)
        try check(OnboardingState.disposition(defaults:defaults) == .skipped && !OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"explicit skip suppresses future automatic launches")
        OnboardingState.record(.completed,defaults:defaults)
        try check(OnboardingState.disposition(defaults:defaults) == .completed && !OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"finishing a reopened wizard records completion")
        OnboardingState.record(.skipped,defaults:defaults)
        try check(OnboardingState.disposition(defaults:defaults) == .completed,"skipping after reopening cannot erase completion")
        reset()
        defaults.set("future-version",forKey:OnboardingState.storageKey)
        try check(!OnboardingState.shouldPresentAutomatically(defaults:defaults,domainName:suite),"unknown future marker protects existing flow")
        var progress=OnboardingProgress()
        try check(progress.step == .welcome && !progress.canGoBack,"wizard begins at welcome")
        progress.back()
        try check(progress.step == .welcome,"back at first step is safe")
        progress.advance()
        try check(progress.step == .git && progress.canGoBack,"next advances one step")
        progress.advance();progress.advance()
        try check(progress.step == .assistant,"repository and AI steps are reachable")
        progress.back()
        try check(progress.step == .repositories,"previous step works")
        progress.advance();progress.advance()
        try check(progress.step == .shortcuts && progress.isLast,"last step is explicit")
        progress.advance()
        try check(progress.step == .shortcuts,"advance cannot escape final step")
        print("ALL ONBOARDING CHECKS PASSED")
    }
}
