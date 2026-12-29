import SwiftUI
import AppKit

@MainActor final class ManagedLocalSetup: ObservableObject {
    static let shared = ManagedLocalSetup()
    enum Phase: Equatable { case idle, downloading(Double), verifying }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var filePresent = false
    @Published private(set) var enginePresent = false
    @Published private(set) var installingEngine = false
    @Published private(set) var brewPresent = false
    @Published private(set) var notice = ""
    private var task: Task<Void, Never>?
    private var operation = UUID()
    func refresh() {
        enginePresent = LocalCompletionConfiguration.engine() != nil
        brewPresent = LocalCompletionConfiguration.brewEngineInstaller() != nil
        filePresent = (try? ManagedModelStore.standard()).map { $0.correctlySizedFile($0.modelURL) } ?? false
    }
    func download() {
        guard task == nil else { return }
        let token = UUID(); operation = token
        notice = ""; phase = .downloading(0)
        task = Task {
            do {
                let store = try ManagedModelStore.standard()
                let downloader = ManagedModelDownload(store: store) { progress in
                    Task { @MainActor in
                        guard self.operation == token, self.task != nil else { return }
                        self.phase = progress.map(Phase.downloading) ?? .verifying
                    }
                }
                try await downloader.start()
                notice = L10n.text("Modèle installé et vérifié.", "Model installed and verified.")
            } catch is CancellationError { notice = L10n.text("Téléchargement annulé.", "Download cancelled.") }
            catch { notice = error.localizedDescription }
            task = nil; phase = .idle; refresh()
        }
    }
    func cancel() { task?.cancel() }
    func installEngine() {
        guard !installingEngine, !enginePresent, brewPresent else { return }
        installingEngine = true; notice = ""
        Task {
            do { try await LocalCompletionConfiguration.installEngine(); notice = L10n.text("Moteur installé.", "Engine installed.") }
            catch { notice = error.localizedDescription }
            installingEngine = false; refresh()
        }
    }
    func remove() {
        guard task == nil else { return }
        do { try ManagedModelStore.standard().remove(); notice = L10n.text("Modèle supprimé.", "Model removed.") }
        catch { notice = error.localizedDescription }
        refresh()
    }
}
struct ManagedLocalAIView: View {
    @StateObject private var setup = ManagedLocalSetup.shared
    @State private var confirmRemove = false
    @State private var confirmEngine = false
    private let model = ManagedLocalModel.recommended
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.text("Sans compte, sans clé API", "No account, no API key"), systemImage: "lock.shield").font(.subheadline.weight(.semibold))
            Text(L10n.text("Une fois installé, l’assistant analyse les changements directement sur ce Mac, même hors connexion. Aucun service en arrière-plan ni envoi du code vers un service externe.", "Once installed, the assistant analyzes changes directly on this Mac, even offline. No background service or code sent to an external service.")).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name).fontWeight(.medium)
                    Text(L10n.text("1,12 Go à télécharger • Apache 2.0", "1.12 GB download • Apache 2.0")).font(.caption).foregroundStyle(.secondary)
                    Link(L10n.text("Modèle officiel Qwen", "Official Qwen model"), destination: ManagedLocalModel.source).font(.caption)
                    Text("~/Library/Application Support/Asternod/Models").font(.caption2.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                if setup.filePresent { Label(L10n.text("Présent", "Present"), systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.caption) }
                else { Text(L10n.text("Non installé", "Not installed")).font(.caption).foregroundStyle(.secondary) }
            }
            switch setup.phase {
            case .idle:
                HStack {
                    Button(setup.filePresent ? L10n.text("Réinstaller", "Reinstall") : L10n.text("Télécharger le modèle", "Download model")) { setup.download() }
                    if setup.filePresent { Button(L10n.text("Supprimer le modèle", "Delete model"), role: .destructive) { confirmRemove = true } }
                }
            case .downloading(let progress):
                ProgressView(value: progress) { Text(L10n.text("Téléchargement : \(Int(progress * 100)) %", "Download: \(Int(progress * 100)) %")) }
                Button(L10n.text("Annuler", "Cancel")) { setup.cancel() }
            case .verifying:
                ProgressView(L10n.text("Vérification SHA-256…", "Verifying SHA-256…"))
                Button(L10n.text("Annuler", "Cancel")) { setup.cancel() }
            }
            Divider()
            HStack {
                Label(L10n.text("Moteur llama.cpp", "llama.cpp engine"), systemImage: setup.enginePresent ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(setup.enginePresent ? Color.green : Color.secondary)
                Spacer()
                Button(L10n.text("Actualiser", "Refresh")) { setup.refresh() }.buttonStyle(.borderless)
            }
            if !setup.enginePresent {
                Text(L10n.text("Installez le moteur une seule fois avec Homebrew. Cette opération est distincte du téléchargement du modèle.", "Install the engine once with Homebrew. This is separate from model download.")).font(.caption).foregroundStyle(.secondary)
                if setup.installingEngine { ProgressView(L10n.text("Installation du moteur avec Homebrew…", "Installing engine with Homebrew…")) }
                else if setup.brewPresent { Button(L10n.text("Installer le moteur avec Homebrew…", "Install engine with Homebrew…")) { confirmEngine = true } }
                else { Text(L10n.text("Homebrew n’a pas été détecté.", "Homebrew not detected.")).font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Text("brew install llama.cpp").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Button(L10n.text("Copier", "Copy")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString("brew install llama.cpp", forType: .string) }.buttonStyle(.borderless)
                }
                Link(L10n.text("Installation et compatibilité Homebrew", "Homebrew installation and compatibility"), destination: ManagedLocalModel.brew).font(.caption)
            }
            Text(L10n.text("Apple Silicon : recommandé, 8 Go de RAM ou plus de préférence. Mac Intel : disponibilité du moteur et performances à vérifier. Le fichier est contrôlé à chaque génération, sans téléchargement automatique.", "Apple Silicon recommended, preferably 8 GB RAM or more. Intel Mac: engine availability and performance may vary. File checked for each generation; no automatic download.")).font(.caption).foregroundStyle(.secondary)
            if !setup.notice.isEmpty { Text(setup.notice).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
        }.onAppear { setup.refresh() }
        .alert(L10n.text("Installer le moteur llama.cpp ?", "Install llama.cpp engine?"), isPresented: $confirmEngine) {
            Button(L10n.text("Installer", "Install")) { setup.installEngine() }
            Button(L10n.text("Annuler", "Cancel"), role: .cancel) {}
        } message: { Text(L10n.text("Homebrew téléchargera llama.cpp et ses dépendances. Aucun modèle n’est téléchargé, aucun mot de passe n’est demandé et aucun service n’est démarré par Asternod.", "Homebrew will download llama.cpp and dependencies. Asternod downloads no model, requests no password and starts no service.")) }
        .confirmationDialog(L10n.text("Supprimer le modèle ?", "Delete model?"), isPresented: $confirmRemove) {
            Button(L10n.text("Supprimer (1,12 Go)", "Delete (1.12 GB)"), role: .destructive) { setup.remove() }
            Button(L10n.text("Annuler", "Cancel"), role: .cancel) {}
        } message: { Text(L10n.text("Vous pourrez le télécharger de nouveau. Aucun dépôt ou réglage Git n’est modifié.", "You can download it again. No repository or Git setting is modified.")) }
    }
}
