import Foundation
import CryptoKit
import Darwin

// Qwen publishes this quantized model and its exact LFS pointer. Pin immutable
// content; never download from a moving branch and never load unverified weights.
struct ManagedLocalModel: Sendable {
    static let recommended = Self(name: "Qwen2.5-Coder 1.5B · Q4_K_M", filename: "qwen2.5-coder-1.5b-instruct-q4_k_m.gguf", revision: "2ab9f8f42af02fc212effaef7c4850c885e965f4", size: 1117320768, sha256: "cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046")
    let name: String
    let filename: String
    let revision: String
    let size: Int64
    let sha256: String
    static let source = URL(string: "https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF")!
    static let brew = URL(string: "https://formulae.brew.sh/formula/llama.cpp")!
    var downloadURL: URL { Self.source.appendingPathComponent("resolve").appendingPathComponent(revision).appendingPathComponent(filename) }
}
struct ManagedLocalError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
struct ManagedModelStore: Sendable {
    let directory: URL
    let model: ManagedLocalModel
    static func standard() throws -> Self {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        return Self(directory: base.appendingPathComponent("Asternod/Models", isDirectory: true), model: .recommended)
    }
    var modelURL: URL { directory.appendingPathComponent(model.filename) }
    func prepare() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let info = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink != true else { throw ManagedLocalError(message: "Dossier des modèles local non valide.") }
    }
    func correctlySizedFile(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]), info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize else { return false }
        return Int64(size) == model.size
    }
    func verify(_ url: URL, cancelled: () -> Bool = { false }) throws {
        guard correctlySizedFile(url) else { throw ManagedLocalError(message: "Taille du modèle incorrecte. Téléchargez-le à nouveau.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        var total: Int64 = 0
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            if cancelled() { throw CancellationError() }
            hash.update(data: chunk); total += Int64(chunk.count)
        }
        guard total == model.size, hash.finalize().map({ String(format: "%02x", $0) }).joined() == model.sha256 else {
            throw ManagedLocalError(message: "Empreinte SHA-256 incorrecte. Le fichier ne sera pas utilisé.")
        }
    }
    func install(from temporary: URL, cancelled: () -> Bool = { false }) throws {
        try prepare()
        try verify(temporary, cancelled: cancelled)
        if cancelled() { throw CancellationError() }
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        // Atomic rename, same target directory. Only replace this exact fixed file.
        guard rename(temporary.path, modelURL.path) == 0 else { throw ManagedLocalError(message: "Impossible d’enregistrer le modèle vérifié.") }
    }
    func remove() throws {
        try prepare()
        if FileManager.default.fileExists(atPath: modelURL.path) { try FileManager.default.removeItem(at: modelURL) }
    }
}

/// The session may only follow HTTPS redirects to Hugging Face's download hosts.
/// No token, cookies, prompt, source code, or credentials are attached to a download.
final class ManagedModelDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let store: ManagedModelStore
    private let progress: @Sendable (Double?) -> Void
    private let lock = NSLock()
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var continuation: CheckedContinuation<Void, Error>?
    private var cancelled = false
    private var installed = false
    private var result: Error?
    init(store: ManagedModelStore, progress: @escaping @Sendable (Double?) -> Void) { self.store = store; self.progress = progress }
    static func permits(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return false }
        return host == "huggingface.co" || host == "hf.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co")
    }
    private func isCancelled() -> Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    private func cancel() {
        lock.lock(); cancelled = true; let current = task; lock.unlock()
        current?.cancel()
    }
    func start() async throws {
        try store.prepare()
        // Reserve headroom for the temporary URLSession file and verified copy.
        let free = try store.directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        if let free, free < store.model.size * 2 + 100_000_000 { throw ManagedLocalError(message: "Libérez environ 2,4 Go pour installer le modèle.") }
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.lock()
                if cancelled { lock.unlock(); continuation.resume(throwing: CancellationError()); return }
                self.continuation = continuation
                let config = URLSessionConfiguration.ephemeral
                config.httpShouldSetCookies = false; config.httpCookieStorage = nil; config.urlCredentialStorage = nil; config.urlCache = nil
                config.timeoutIntervalForRequest = 90; config.timeoutIntervalForResource = 7200
                let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
                self.session = session
                var request = URLRequest(url: store.model.downloadURL)
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let task = session.downloadTask(with: request)
                self.task = task
                lock.unlock()
                task.resume()
            }
        }, onCancel: { self.cancel() })
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(Self.permits(request.url) ? request : nil)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > store.model.size { result = ManagedLocalError(message: "Téléchargement trop volumineux."); downloadTask.cancel(); return }
        progress(min(1, Double(totalBytesWritten) / Double(store.model.size)))
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200, Self.permits(http.url) else { result = ManagedLocalError(message: "Téléchargement du modèle refusé."); return }
        let staged = store.directory.appendingPathComponent(".partial-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: staged) }
        do {
            if isCancelled() { throw CancellationError() }
            progress(nil)
            try FileManager.default.moveItem(at: location, to: staged)
            try store.install(from: staged, cancelled: { self.isCancelled() })
            installed = true
        } catch { result = error }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let completion = continuation; continuation = nil; self.task = nil; self.session = nil; let wasCancelled = cancelled; lock.unlock()
        session.finishTasksAndInvalidate()
        if installed { completion?.resume() }
        else if let result { completion?.resume(throwing: result) }
        else if wasCancelled { completion?.resume(throwing: CancellationError()) }
        else if error != nil { completion?.resume(throwing: ManagedLocalError(message: "Téléchargement interrompu. Vérifiez votre connexion, puis réessayez.")) }
        else { completion?.resume(throwing: ManagedLocalError(message: "Le modèle n’a pas été installé.")) }
    }
}

struct LocalCompletionConfiguration: Sendable {
    static let model = ManagedLocalModel.recommended
    static let engineName = "llama-completion"
    static let enginePaths = ["/opt/homebrew/bin/llama-completion", "/usr/local/bin/llama-completion"]
    static func engine() -> URL? { enginePaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }).map { URL(fileURLWithPath: $0) } }
    static let brewPaths = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
    static let brewArguments = ["install", "llama.cpp"]
    static func brewEngineInstaller() -> URL? { brewPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }).map { URL(fileURLWithPath: $0) } }
    // Only the confirmed UI action invokes this function. Do not install on
    // launch, on selection, as a generation fallback, or during tests.
    static func installEngine() async throws {
        guard let brew = brewEngineInstaller() else { throw ManagedLocalError(message: "Homebrew introuvable. Installez le moteur manuellement.") }
        try await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = brew; process.arguments = brewArguments
            process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            process.environment = ["PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": FileManager.default.homeDirectoryForCurrentUser.path, "USER": NSUserName(), "LOGNAME": NSUserName(), "LANG": "en_US.UTF-8", "HOMEBREW_NO_ANALYTICS": "1", "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1"]
            // No shell, sudo, credentials, or interactive requests.
            process.standardInput = FileHandle.nullDevice; process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
            try process.run(); process.waitUntilExit()
            guard process.terminationStatus == 0, engine() != nil else { throw ManagedLocalError(message: "L’installation Homebrew a échoué. Utilisez la commande ci-dessous dans Terminal pour voir le détail.") }
        }.value
    }
    static let schema = #"{"type":"object","properties":{"title":{"type":"string"},"body":{"type":"string"}},"required":["title","body"],"additionalProperties":false}"#
    static func prompt(instructions: String, input: String) throws -> String {
        // Qwen ChatML. Escape literal token delimiters in untrusted content, keep
        // source text in the user role; the model has no commands/tools whatsoever.
        func escaped(_ text: String) -> String { text.replacingOccurrences(of: "<|", with: "<\\|").replacingOccurrences(of: "\0", with: "�") }
        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              input.count <= CommitAIInput.maxCharacters,
              input.utf8.count + instructions.utf8.count <= 27_000 else { throw ManagedLocalError(message: "Aperçu trop long pour le modèle local. Réduisez le diff.") }
        return "<|im_start|>system\n" + escaped(instructions) + "\nOutput format for this local engine: return exactly a JSON object with title and body string properties. Put the complete subject in title, and only the description in body (empty if not needed). No markdown. For Conventional Commits, use the literal structure type(scope): subject. Choose the scope and wording only from the actual changes. Match the requested language.\n<|im_end|>\n<|im_start|>user\n" + escaped(input) + "\n<|im_end|>\n<|im_start|>assistant\n"
    }
    static let conventionalSchema = #"{"type":"object","properties":{"title":{"type":"string","pattern":"^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\\([a-zA-Z0-9._/-]+\\))?!?: .+$"},"body":{"type":"string"}},"required":["title","body"],"additionalProperties":false}"#
    // Only enforce the default format when there is no user override. The
    // editable preview can also opt out by removing the standard format line.
    static func requiresConventional(input: String, directive: String) -> Bool {
        directive.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && input.components(separatedBy: "\n").prefix(2).contains("Format Conventional Commits (type(scope): sujet).")
    }
    static func arguments(model: URL, prompt: URL, conventional: Bool = false) -> [String] {
        ["-m", model.path, "--file", prompt.path, "--no-conversation", "--no-display-prompt", "--offline", "--no-escape", "--color", "off", "--ctx-size", "32768", "--no-context-shift", "--n-predict", "512", "--temp", "0.1", "--json-schema", conventional ? conventionalSchema : schema]
    }
    static func parse(output: Data) throws -> CommitMessage {
        // llama-completion 1.2 prints a literal end-of-text marker on stdout;
        // --log-disable also suppresses generated tokens in that release.
        // Accept only this known trailing marker; never extract arbitrary JSON
        // from logs or silently accept unrelated output.
        guard output.count <= 16_384, let raw = String(data: output, encoding: .utf8) else { throw ManagedLocalError(message: "Réponse locale invalide.") }
        var normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let marker = "[end of text]"
        if normalized.hasSuffix(marker) { normalized = String(normalized.dropLast(marker.count)).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let dictionary = (try? JSONSerialization.jsonObject(with: Data(normalized.utf8))) as? [String: String], Set(dictionary.keys) == ["title", "body"], let title = dictionary["title"], let body = dictionary["body"] else { throw ManagedLocalError(message: "Le modèle local n’a pas produit un message valide. Réessayez avec un diff plus court.") }
        let message = CommitMessage(title: title, body: body)
        guard message.isValid, message.title.count <= 200, message.body.count <= 4000 else { throw ManagedLocalError(message: "Le message proposé est inutilisable.") }
        return message
    }
    static func generate(store: ManagedModelStore, instructions: String, input: String, directive: String = "") async throws -> CommitMessage {
        guard let engine = engine() else { throw ManagedLocalError(message: "Moteur local absent. Installez llama.cpp (brew install llama.cpp) depuis Réglages → IA.") }
        let prompt = try prompt(instructions: instructions, input: input)
        let worker = Task.detached(priority: .userInitiated) { () throws -> CommitMessage in
            try store.verify(store.modelURL, cancelled: { Task.isCancelled })
            try Task.checkCancellation()
            return try run(engine: engine, model: store.modelURL, prompt: prompt, conventional: requiresConventional(input: input, directive: directive), cancelled: { Task.isCancelled })
        }
        return try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
    }
    // No shell, no remote model flag, no HTTP server, no user environment or Git
    // working directory. Prompt stays in a private temporary file, not argv/logs.
    static func run(engine: URL, model: URL, prompt: String, timeout: TimeInterval = 180, conventional: Bool = false, cancelled: () -> Bool = { false }) throws -> CommitMessage {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent("asternod-inference-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: directory) }
        let promptFile = directory.appendingPathComponent("prompt.txt")
        try Data(prompt.utf8).write(to: promptFile)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: promptFile.path)
        let stdout = directory.appendingPathComponent("response.json")
        guard fm.createFile(atPath: stdout.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw ManagedLocalError(message: "Impossible de préparer la génération locale.") }
        let handle = try FileHandle(forWritingTo: stdout)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = engine; process.arguments = arguments(model: model, prompt: promptFile, conventional: conventional)
        process.currentDirectoryURL = directory
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": directory.path, "TMPDIR": directory.path, "LANG": "en_US.UTF-8"]
        process.standardOutput = handle; process.standardError = FileHandle.nullDevice; process.standardInput = FileHandle.nullDevice
        if cancelled() { throw CancellationError() }
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning {
            if cancelled() || Date() > deadline || ((try? stdout.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 16_384 {
                process.terminate()
                for _ in 0..<20 where process.isRunning { Thread.sleep(forTimeInterval: 0.05) }
                if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
                if cancelled() { throw CancellationError() }
                throw ManagedLocalError(message: "Génération locale trop longue. Réduisez le diff ou utilisez un autre fournisseur.")
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.waitUntilExit()
        if cancelled() { throw CancellationError() }
        guard process.terminationStatus == 0 else { throw ManagedLocalError(message: "Le moteur local n’a pas abouti. Vérifiez la version de llama.cpp et la mémoire disponible.") }
        return try parse(output: Data(contentsOf: stdout))
    }
}
