import Foundation

enum OnboardingDisposition:String,Sendable {
    case completed,skipped
}

/// A read-only first-launch decision. Preference presence (even an empty
/// repository array) means this is an existing installation. Nothing in the
/// automatic gate writes preferences or changes the existing workflow.
enum OnboardingState {
    static let storageKey="asternodOnboardingV1"
    static let existingPreferenceKeys:Set<String>=[
        "repos","selectedRepo","favoriteRepos","recentRepos",
        "gitlaneTheme","arborMenuBarExtra","arborDensity","arborGitExecutable",
        "arborEditor","arborLocalRefresh","arborSummaryRefresh",
        "graphAllBranches","graphPageSize","graphLaneScale","graphShowAuthor",
        "graphShowDate","graphShowSHA","graphShowRefs",
        "unifiedGraphRatio","unifiedDiffRatio","workingFileRatio","historyTopRatio",
        "branchesTopRatio","reviewFileRatio","arborLocalBranchesOpen",
        "arborRemoteBranchesOpen","arborGeneratedGroup","autoOpenReviewFile",
        "diffSideBySide","diffFontSize","diffLineNumbers","partialCompareMode",
        "commitAIProvider","commitAIOpenAIModel","commitAIClaudeModel",
        "commitAIOllamaModel","commitAIConventional","commitAILanguage","commitAIDirective",
        "asternodShortcutsV1","asternodSettingsTab","asternodUILanguage"
    ]

    static func shouldPresentAutomatically(persistedKeys:Set<String>)->Bool {
        !persistedKeys.contains(storageKey) && persistedKeys.isDisjoint(with:existingPreferenceKeys)
    }

    static func shouldPresentAutomatically(defaults:UserDefaults = .standard,domainName:String?=nil)->Bool {
        // AppStorage may register default values without persisting user
        // choices. An actual bundle installation must examine only its
        // persistent application domain, not the registration domain.
        let domain=domainName ?? (defaults === UserDefaults.standard ? Bundle.main.bundleIdentifier:nil)
        if let domain {
            let keys=Set((defaults.persistentDomain(forName:domain) ?? [:]).keys)
            return shouldPresentAutomatically(persistedKeys:keys)
        }
        let keys=existingPreferenceKeys.union([storageKey]).filter{defaults.object(forKey:$0) != nil}
        return shouldPresentAutomatically(persistedKeys:Set(keys))
    }

    static func disposition(defaults:UserDefaults = .standard)->OnboardingDisposition? {
        defaults.string(forKey:storageKey).flatMap(OnboardingDisposition.init(rawValue:))
    }

    static func record(_ disposition:OnboardingDisposition,defaults:UserDefaults = .standard){
        // Reopening the assistant is always possible; skipping a reopened
        // assistant must not turn a previously completed setup into a skipped one.
        if self.disposition(defaults:defaults) == .completed && disposition == .skipped{return}
        defaults.set(disposition.rawValue,forKey:storageKey)
    }
}

enum OnboardingStep:Int,CaseIterable,Identifiable,Sendable {
    case welcome,git,repositories,assistant,shortcuts
    var id:Int{rawValue}
    var title:String{
        switch self{
        case .welcome:return L10n.text("Bienvenue", "Welcome")
        case .git:return "Git"
        case .repositories:return L10n.text("Dépôts", "Repositories")
        case .assistant:return L10n.text("Assistant IA", "AI assistant")
        case .shortcuts:return L10n.text("Premiers pas", "Getting started")
        }
    }
    var subtitle:String{
        switch self{
        case .welcome:return L10n.text("Découvrir Asternod", "Discover Asternod")
        case .git:return L10n.text("Détection et identité", "Detection and identity")
        case .repositories:return L10n.text("Importer ou cloner", "Import or clone")
        case .assistant:return L10n.text("Entièrement facultatif", "Entirely optional")
        case .shortcuts:return L10n.text("Naviguer plus vite", "Navigate faster")
        }
    }
    var next:Self?{Self(rawValue:rawValue+1)}
    var previous:Self?{Self(rawValue:rawValue-1)}
}

struct OnboardingProgress:Equatable,Sendable {
    private(set) var step:OnboardingStep = .welcome
    var canGoBack:Bool{step.previous != nil}
    var isLast:Bool{step.next == nil}
    mutating func advance(){if let next=step.next{step=next}}
    mutating func back(){if let previous=step.previous{step=previous}}
}
