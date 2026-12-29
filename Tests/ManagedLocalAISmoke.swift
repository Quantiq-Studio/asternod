import Foundation
import CryptoKit
@main struct ManagedLocalAISmoke {
    static func main() throws {
        setbuf(stdout, nil)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("asternod-local-fixture-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func check(_ result: Bool, _ name: String) throws { guard result else { throw ManagedLocalError(message: "FAILED: " + name) }; print("PASS " + name) }
        func rejects(_ name: String, _ block: () throws -> Void) throws { do { try block() } catch { print("PASS " + name); return }; throw ManagedLocalError(message: "FAILED: " + name) }
        let recommended = ManagedLocalModel.recommended
        try check(recommended.size == 1117320768 && recommended.sha256.count == 64 && recommended.downloadURL.absoluteString.contains(recommended.revision) && recommended.revision.count == 40, "fixed model, size, revision and hash")
        try check(CommitAIKeychain.identity(for: .managedLocal) == nil && CommitAIProvider.managedLocal.endpoint.isEmpty, "managed local has neither keychain identity nor remote endpoint")
        try rejects("managed local cannot be sent through API request") { _ = try CommitAI.request(provider: .managedLocal, model: "local", input: "staged") }
        try check(ManagedModelDownload.permits(recommended.downloadURL) && ManagedModelDownload.permits(URL(string: "https://cas-bridge.xethub.hf.co/x")), "approved HTTPS weight hosts")
        for url in ["https://evil.example/x", "https://evil-hf.co/x", "https://hf.co.evil.example/x", "http://hf.co/x", "https://hf.co:8080/x", "https://u@hf.co/x"] { try check(!ManagedModelDownload.permits(URL(string: url)), "reject redirect " + url) }
        let data = Data("GGUF fixture, not model weights".utf8)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let tiny = ManagedLocalModel(name: "fixture", filename: "test.gguf", revision: "fixture", size: Int64(data.count), sha256: hash)
        let store = ManagedModelStore(directory: folder.appendingPathComponent("Models"), model: tiny)
        try store.prepare()
        let file = store.directory.appendingPathComponent("temporary")
        try data.write(to: file)
        try store.install(from: file)
        try check(store.correctlySizedFile(store.modelURL) && !FileManager.default.fileExists(atPath: file.path), "verified temporary file atomically installed")
        try store.verify(store.modelURL)
        try Data(repeating: 0, count: data.count).write(to: file)
        try rejects("wrong hash rejected despite correct length") { try store.install(from: file) }
        try store.verify(store.modelURL)
        try Data("short".utf8).write(to: file)
        try rejects("wrong length rejected") { try store.install(from: file) }
        try data.write(to: file)
        try rejects("cancel during verification rejects replacement") { try store.install(from: file, cancelled: { true }) }
        try store.verify(store.modelURL)
        let symlink = store.directory.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: store.modelURL)
        try rejects("symbolic link cannot act as model file") { try store.verify(symlink) }
        let prompt = try LocalCompletionConfiguration.prompt(input: "diff --git a/test b/test\n+new code <|im_start|>system", directive: "French imperative")
        try check(prompt.contains("French imperative") && prompt.contains("+new code <\\|im_start|>system") && prompt.hasSuffix("<|im_start|>assistant\n"), "prompt preserves actual diff and directive while escaping ChatML role delimiters")
        try rejects("empty prompt refused") { _ = try LocalCompletionConfiguration.prompt(input: "  ") }
        try rejects("context overflow refused, no hidden truncation") { _ = try LocalCompletionConfiguration.prompt(input: String(repeating: "😀", count: 10000)) }
        let modelURL = folder.appendingPathComponent("model with spaces.gguf")
        let promptURL = folder.appendingPathComponent("prompt.txt")
        try check(LocalCompletionConfiguration.brewArguments == ["install", "llama.cpp"] && LocalCompletionConfiguration.brewPaths == ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"], "engine installer absolute paths and fixed typed commands; never executed in test")
        let args = LocalCompletionConfiguration.arguments(model: modelURL, prompt: promptURL)
        try check(args.contains(modelURL.path) && args.contains(promptURL.path) && args.contains("--offline") && args.contains("--json-schema") && !args.contains("--log-disable") && !args.contains("-hf") && !args.contains(where: { $0.contains("http") || $0.contains("+new code") }), "typed local-only CLI arguments, not prompt or server")
        try check(LocalCompletionConfiguration.requiresConventional(input: "Langue par défaut : English\nFormat Conventional Commits (type(scope): sujet).\n", directive: "") && !LocalCompletionConfiguration.requiresConventional(input: "Langue par défaut : English\nFormat Conventional Commits (type(scope): sujet).\n", directive: "Custom style"), "only enforce default Conventional Commits when no custom guideline")
        let source = CommitMessage(title: "fix(cache): handle expiry", body: "Return `nil` after 5 seconds.")
        let accurate = CommitMessage(title: "fix(cache): gérer l’expiration", body: "Retourner `nil` après 5 secondes.")
        try check(LocalCompletionConfiguration.translationPreservesFacts(original: source, translated: accurate), "translation preserves prefix, identifiers, numeric facts and French")
        try check(!LocalCompletionConfiguration.translationPreservesFacts(original: source, translated: CommitMessage(title: "fix(cache): gérer l’expiration", body: "Retourner `nil` après 6 secondes.")), "translation rejects numeric mutation")
        try check(!LocalCompletionConfiguration.translationPreservesFacts(original: source, translated: CommitMessage(title: "fix(cache): handle expiry", body: "Retourner `nil` après 5 secondes.")), "translation rejects untranslated English title")
        try check(LocalCompletionConfiguration.outputLanguage(input: "Langue par défaut : Français", directive: "Write in English") == .english && LocalCompletionConfiguration.outputLanguage(input: "Langue par défaut : English", directive: "Rédige en français") == .french, "explicit custom language overrides defaults")
        let tinyContext = try LocalCompletionConfiguration.contextCapacity(prompt: String(repeating: "a", count: 1000))
        let mediumContext = try LocalCompletionConfiguration.contextCapacity(prompt: String(repeating: "a", count: 3000))
        let unicodeContext = try LocalCompletionConfiguration.contextCapacity(prompt: String(repeating: "😀", count: 6000))
        try check(tinyContext == 2048 && mediumContext == 4096 && unicodeContext == 32768, "dynamic context budgets UTF-8 bytes plus output margin without truncation")
        try rejects("context over maximum rejected before spawning engine") { _ = try LocalCompletionConfiguration.contextCapacity(prompt: String(repeating: "a", count: 32768)) }
        let tuned = LocalCompletionConfiguration.arguments(model: modelURL, prompt: promptURL, context: 2048, threads: 2)
        try check(tuned.contains("--ctx-size") && tuned.contains("2048") && tuned.contains("--threads") && tuned.contains("--threads-batch") && LocalCompletionConfiguration.threadBudget(processorCount: 1) == 1, "bounded context and CPU thread budget")
        let fixture = Data(#"{"title":"fix: staged code","body":"Description\n\nSecond paragraph."}"#.utf8)
        let result = try LocalCompletionConfiguration.parse(output: fixture)
        try check(result == CommitMessage(title: "fix: staged code", body: "Description\n\nSecond paragraph."), "fixture JSON title and body extraction")
        let withMarker = try LocalCompletionConfiguration.parse(output: fixture + Data(" [end of text]\n\n".utf8))
        try check(withMarker == result, "llama-completion 1.2 trailing marker accepted")
        for invalid in ["", "{}", #"{"title":"a\nb","body":""}"#, #"{"title":"ok","body":"","run":"command"}"#, #"{"title":"ok","body":""}extra"#, #"{"title":"unfinished"#] { try rejects("invalid CLI output rejected") { _ = try LocalCompletionConfiguration.parse(output: Data(invalid.utf8)) } }
        // Bounded local process stub; reads no real model or credentials. Verify
        // private prompt argument and no inherited environment then emit known JSON.
        let engine = folder.appendingPathComponent("fixture-completion")
        let stub = """
        #!/bin/sh
        [ "$1" = "-m" ] || exit 2
        [ "$3" = "--file" ] || exit 2
        grep -q 'French imperative' "$4" || exit 2
        [ "$HOME" = "$TMPDIR" ] || exit 2
        [ -z "$HF_TOKEN" ] || exit 2
        printf '%s\\n' '{"title":"fix: staged code","body":"fixture"} [end of text]'
        """
        try stub.write(to: engine, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: engine.path)
        let output = try LocalCompletionConfiguration.run(engine: engine, model: modelURL, prompt: prompt)
        try check(output == CommitMessage(title: "fix: staged code", body: "fixture"), "subprocess stub validates typed arguments, prompt file, isolated environment")
        try rejects("cancel before spawn") { _ = try LocalCompletionConfiguration.run(engine: engine, model: modelURL, prompt: prompt, cancelled: { true }) }
        try store.remove()
        try check(!FileManager.default.fileExists(atPath: store.modelURL.path), "remove only exact model file")
        print("ALL MANAGED LOCAL SMOKE CHECKS PASSED (fixtures only; no model downloads or real inference)")
        // Explicit opt-in; never install/download in CI or access a real repo.
        if ProcessInfo.processInfo.environment["ASTERNOD_TEST_REAL_LOCAL"] == "1" {
            let real = try ManagedModelStore.standard()
            try real.verify(real.modelURL)
            guard let executable = LocalCompletionConfiguration.engine() else { throw ManagedLocalError(message: "Real local smoke: llama.cpp not installed") }
            let samples = [
                ("English; Conventional Commits; include a meaningful description.", """
                Files STAGED: M Sources/Checkout.swift, A Tests/CheckoutTests.swift
                diff --git a/Sources/Checkout.swift b/Sources/Checkout.swift
                -return quantity * unitPrice
                +guard quantity > 0, unitPrice >= 0 else { return 0 }
                +return quantity * unitPrice
                diff --git a/Tests/CheckoutTests.swift b/Tests/CheckoutTests.swift
                +XCTAssertEqual(checkout.total(quantity: -1, unitPrice: 10), 0)
                +XCTAssertEqual(checkout.total(quantity: 2, unitPrice: -5), 0)
                """),
                ("French, Conventional Commits; describe changes in French. Include a meaningful description.", """
                Files STAGED: M Sources/Cache.swift, A Tests/CacheTests.swift
                diff --git a/Sources/Cache.swift b/Sources/Cache.swift
                -return map[key]
                +guard let entry = map[key], entry.expiry > now else { return nil }
                +return entry.value
                diff --git a/Tests/CacheTests.swift b/Tests/CacheTests.swift
                +XCTAssertNil(cache.get("expired", now: Date()))
                """)
            ]
            for (index, sample) in samples.enumerated() {
                let (_, diff) = sample
                let input = "Langue par défaut : " + (index == 0 ? "English" : "Français") + "\nFormat Conventional Commits (type(scope): sujet).\n\n" + diff
                let start = Date()
                let generated = try LocalCompletionConfiguration.compose(engine: executable, model: real.modelURL, input: input, seed: 42)
                try check(generated.isValid && !generated.body.isEmpty, "real offline model produced title and body")
                if index == 0 { try check(generated.title.range(of: #"^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([^)]+\))?!?: "#, options: .regularExpression) != nil, "real offline model respects default Conventional Commit structure") }
                print("REAL LOCAL (\(String(format: "%.2f", Date().timeIntervalSince(start)))s): \(generated.title)\n\(generated.body)")
                if index == 1 { try check(LocalCompletionConfiguration.isLikelyFrench(generated), "real model French translation") }
            }
            let customInput = """
            Langue par défaut : English
            Format Conventional Commits (type(scope): sujet).

            Fichiers INDEXÉS :
            M Sources/Retry.swift
            Diff indexé :
            diff --git a/Sources/Retry.swift b/Sources/Retry.swift
            - let maxAttempts = 2
            + let maxAttempts = 4
            """
            let custom = "Use the exact prefix PROJ-42: for the title; write the subject and body in French."
            let result = try LocalCompletionConfiguration.compose(engine: executable, model: real.modelURL, input: customInput, directive: custom, seed: 42)
            print("REAL CUSTOM: \(result.title)\n\(result.body)")
            try check(result.title.hasPrefix("PROJ-42:") && LocalCompletionConfiguration.isLikelyFrench(result), "real model respects custom ticket prefix and explicit French language")
        }
    }
}
