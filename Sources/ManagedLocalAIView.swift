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
                notice = "Modèle installé et vérifié."
            } catch is CancellationError { notice = "Téléchargement annulé." }
            catch { notice = error.localizedDescription }
            task = nil; phase = .idle; refresh()
        }
    }
    func cancel() { task?.cancel() }
    func installEngine() {
        guard !installingEngine, !enginePresent, brewPresent else { return }
        installingEngine = true; notice = ""
        Task {
            do { try await LocalCompletionConfiguration.installEngine(); notice = "Moteur installé." }
            catch { notice = error.localizedDescription }
            installingEngine = false; refresh()
        }
    }
    func remove() {
        guard task == nil else { return }
        do { try ManagedModelStore.standard().remove(); notice = "Modèle supprimé." }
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
            Label("Sans compte, sans clé API", systemImage: "lock.shield").font(.subheadline.weight(.semibold))
            Text("Une fois installé, l’assistant analyse les changements directement sur ce Mac, même hors connexion. Aucun service en arrière-plan ni envoi du code vers un service externe.").font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name).fontWeight(.medium)
                    Text("1,12 Go à télécharger • Apache 2.0").font(.caption).foregroundStyle(.secondary)
                    Link("Modèle officiel Qwen", destination: ManagedLocalModel.source).font(.caption)
                    Text("~/Library/Application Support/Asternod/Models").font(.caption2.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                if setup.filePresent { Label("Présent", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.caption) }
                else { Text("Non installé").font(.caption).foregroundStyle(.secondary) }
            }
            switch setup.phase {
            case .idle:
                HStack {
                    Button(setup.filePresent ? "Réinstaller" : "Télécharger le modèle") { setup.download() }
                    if setup.filePresent { Button("Supprimer le modèle", role: .destructive) { confirmRemove = true } }
                }
            case .downloading(let progress):
                ProgressView(value: progress) { Text("Téléchargement : \(Int(progress * 100)) %") }
                Button("Annuler") { setup.cancel() }
            case .verifying:
                ProgressView("Vérification SHA-256…")
                Button("Annuler") { setup.cancel() }
            }
            Divider()
            HStack {
                Label("Moteur llama.cpp", systemImage: setup.enginePresent ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(setup.enginePresent ? Color.green : Color.secondary)
                Spacer()
                Button("Actualiser") { setup.refresh() }.buttonStyle(.borderless)
            }
            if !setup.enginePresent {
                Text("Installez le moteur une seule fois avec Homebrew. Cette opération est distincte du téléchargement du modèle.").font(.caption).foregroundStyle(.secondary)
                if setup.installingEngine { ProgressView("Installation du moteur avec Homebrew…") }
                else if setup.brewPresent { Button("Installer le moteur avec Homebrew…") { confirmEngine = true } }
                else { Text("Homebrew n’a pas été détecté.").font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Text("brew install llama.cpp").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Button("Copier") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString("brew install llama.cpp", forType: .string) }.buttonStyle(.borderless)
                }
                Link("Installation et compatibilité Homebrew", destination: ManagedLocalModel.brew).font(.caption)
            }
            Text("Apple Silicon : recommandé, 8 Go de RAM ou plus de préférence. Mac Intel : disponibilité du moteur et performances à vérifier. Le fichier est contrôlé à chaque génération, sans téléchargement automatique.").font(.caption).foregroundStyle(.secondary)
            if !setup.notice.isEmpty { Text(setup.notice).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
        }.onAppear { setup.refresh() }
        .alert("Installer le moteur llama.cpp ?", isPresented: $confirmEngine) {
            Button("Installer") { setup.installEngine() }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Homebrew téléchargera llama.cpp et ses dépendances. Aucun modèle n’est téléchargé, aucun mot de passe n’est demandé et aucun service n’est démarré par Asternod.") }
        .confirmationDialog("Supprimer le modèle ?", isPresented: $confirmRemove) {
            Button("Supprimer (1,12 Go)", role: .destructive) { setup.remove() }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Vous pourrez le télécharger de nouveau. Aucun dépôt ou réglage Git n’est modifié.") }
    }
}
