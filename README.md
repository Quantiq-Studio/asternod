# Asternod for Git™ — a native Git client for macOS

<img src="Assets/Asternod.png" alt="Asternod icon" width="128">

Free and open-source Git client by **Quantiq Studio**. Native SwiftUI, local-first, no account or subscription. Asternod is an independent product by Quantiq Studio; it is not affiliated with or endorsed by the Git Project. French/English interface; macOS 14+ (Apple Silicon and Intel builds). **Public beta:** back up important work and try Git operations in a disposable repository first.

[License: MIT](LICENSE) · [Roadmap](ROADMAP.md) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)

## Installation

### Homebrew (build from source)

```sh
brew tap quantiq-studio/asternod
brew trust --formula quantiq-studio/asternod/asternod-source
brew install --formula quantiq-studio/asternod/asternod-source
asternod
```

This builds locally using Xcode, verifies the source archive checksum and opens the installed native app. The first compilation takes a little time. Upgrade with `brew upgrade --formula quantiq-studio/asternod/asternod-source`. No Mac App Store account is needed. A precompiled, Developer ID-signed and notarized cask will follow after the company certificate is available. See the [official tap](https://github.com/Quantiq-Studio/homebrew-asternod).

If access to a protected repository is denied, use **Allow folder again** (Réautoriser le dossier) in Asternod, or allow the relevant folder in macOS Privacy & Security → Files and Folders and choose Retry. Asternod pauses background refresh for that repository and never repeats a write operation automatically. Source builds are ad hoc signed: macOS may ask again after an upgrade until Developer ID-signed distribution is available. Full Disk Access is not required for this recovery flow.

## Build from source

Install Xcode or its Command Line Tools, then:

```sh
git clone https://github.com/Quantiq-Studio/asternod.git
cd asternod
./scripts/test.sh
./build.sh
open build/Asternod.app
```

For a universal binary: `ASTERNOD_ARCH=universal ./build.sh`. Local builds use ad-hoc signing; this is not a distributable Developer ID signature. See [release instructions](docs/RELEASING.md).

## Features

- Branches, commit graph, changes, file diffs and resizable panes in one workspace.
- Stage/unstage/discard by file, hunk or line; commit, stash, switch, merge, rebase and sync with explicit confirmations.
- Integrated three-way text conflict resolution, choose blocks and edit the result; guarded save/stage, explicit continue/abort. External editor fallback for special conflicts.
- Git detection, config, clone and init; configurable settings, menu bar shortcut and native macOS menus.

## Utilisation
L’interface unifiée montre les branches à gauche, le graphe au centre et les fichiers à droite. Le choix du dépôt se trouve en haut de la colonne gauche. Cliquer sur une branche compare depuis HEAD sans checkout, affiche la date du dernier commit et centre le graphe sur celui-ci. Si le commit est hors de la pagination, l’historique s’étend ou affiche temporairement la branche inspectée, avec retour au graphe général ; cliquer sur un commit affiche ses fichiers. Un clic sur un fichier ouvre un diff sous le graphe, avec séparateurs ajustables et mode agrandi qui conserve la sélection.
1. Ouvrir Asternod. Ajouter un dépôt, cloner ou scanner un dossier pour retrouver vos projets.
2. Choisir Tous, Modifiés ou À sync. La branche, les changements et les commits à pousser/récupérer sont affichés d’après l’état local et les dernières références distantes récupérées. Aucun fetch automatique.
3. Utiliser ⌘1 pour les modifications locales, ⌘4 pour le stash, ⌘5 pour les worktrees et ⌘R pour actualiser. Le bouton d’apparence en haut à gauche permet de choisir Système, Clair ou Sombre.
4. Modifications : fichiers en conflit, à indexer et indexés séparés ; diff numéroté/coloré, sélection par fichier, bloc ou ligne modifiée, abandon de fichier ou sélection sous confirmation et commit des fichiers indexés. Caches Finder/Python signalés, fichiers binaires expliqués ; fichiers non suivis envoyés à la Corbeille. Les modifications non indexées sont restaurées depuis l’index sans effacer les lignes déjà indexées.
5. Branches : bascule depuis l’en-tête ou la liste, création, merge, rebase. Un dépôt sale doit être nettoyé par commit/stash d’abord. Git signale les branches déjà actives dans un autre worktree.
6. Historique : graphe basé sur les vrais parents des commits (courbes colorées, anneau pour les merges, repère HEAD), toutes les branches ou branche active, recherche SHA/message/auteur/référence parmi les commits chargés, pagination par 250 jusqu’à 5000. Sélectionner un commit affiche son inspecteur et le diff par fichier (premier parent pour les merges). Cliquez sur les lignes pour les sélectionner ou désélectionner, utilisez ⇧ clic pour une plage (dans une même colonne en mode côte à côte) ou ⌘ clic pour une sélection multiple. Le menu Copier et le clic droit permettent de copier le code, les lignes avec signes +/− ou le diff affiché. ⌘C copie le code sélectionné. Cette consultation ne modifie aucun fichier ni commit.
7. Stash : inclut fichiers suivis et non suivis, pas ignorés ; appliquer conserve le stash, appliquer et retirer le supprime si Git réussit.
8. Fetch, pull fast-forward ou rebase, push de la branche explicitement affichée. Force-with-lease est optionnel, protégé par la référence amont observée et interdit sur les branches principales nommées.
9. Conflits : sélectionner un fichier en conflit puis Résoudre le conflit. Comparer base/actuel/entrant, choisir un fichier complet, chaque bloc ou les lignes individuelles ; le résultat du bloc actif et le fichier fusionné sont affichés en direct, avec provenance des lignes et coloration syntaxique. Validez chaque bloc, ou retouchez le fichier manuellement. Passez au conflit suivant après l’indexation sans quitter la page. Enregistrer et indexer uniquement ce fichier après confirmation, puis continuer/annuler séparément. Les conflits binaires, les suppressions/renommages, les modes différents et encodages spéciaux nécessitent l’éditeur externe.
10. Les séparateurs sont redimensionnables (double-clic pour réinitialiser), les tailles sont mémorisées et Agrandir bascule vers le fichier plein écran utile.
11. Les identifiants sont gérés par Git/SSH/Keychain existants ; le mode non interactif remonte les erreurs plutôt que demander des secrets. Authentifier dans le terminal si nécessaire.
Le moteur vérifie l’état de la branche et de HEAD avant mutation, ainsi que l’index avant un commit. Pas de modification Git automatique.

## Intégration macOS
Asternod est une application macOS normale : menu actif Asternod, Dock, Cmd-Tab, titre du dépôt et menus Dépôt / Git. Le raccourci de barre des menus reste facultatif dans Réglages → Apparence.

## Réglages
Ouvrir la roue dentée ou ⌘,. Six onglets : Général, Apparence, Historique, Diff et fichiers, Git, IA. Les préférences d’Asternod sont persistantes ; les changements de configuration Git doivent être validés individuellement (bouton OK puis Enregistrer). Le retour aux paramètres Asternod par défaut ne modifie pas les dépôts ni les fichiers Git config.

## Installation Git et nouveaux dépôts
- Réglages → Git : détecte la version et le chemin de Git (Homebrew ou outils Apple), permet de choisir l’exécutable disponible. Si Git n’est pas présent, installation assistée via Homebrew ou les Command Line Tools d’Apple. Aucun téléchargement automatique au démarrage.
- Configuration globale ou locale : nom, e-mail, branche initiale, pull.rebase, fetch.prune, push.default, core.autocrlf. Les valeurs d’identité et de configuration existantes sont conservées tant qu’aucune modification n’est validée. Les commandes Git d’Asternod conservent leurs options explicites et leurs protections.
- Dépôts → Cloner : HTTPS, SSH ou chemin local, dossier parent, nom, branche facultative, profondeur 1 facultative. Refuse un dossier existant et les URL avec identifiants HTTPS ou jetons. Authentification via Git/SSH/Keychain existants ; si un dépôt privé requiert un assistant d’authentification, finir la configuration dans le terminal.
- Dépôts → menu … → Initialiser un dépôt : dossier nouveau ou existant non-Git ; refuse un dossier situé dans un dépôt existant.


## Premier lancement

Sur une installation fraîche, un assistant guide la configuration de Git, l’ajout ou le clonage de dépôts, le choix facultatif de l’IA et les raccourcis. Il peut être ignoré ou relancé depuis Réglages → Général ou le menu Dépôt sans réinitialiser les préférences. Les utilisateurs existants conservent leurs dépôts et réglages.

## Navigation et synchronisation

⌘K ouvre les actions rapides : recherchez un dépôt, une branche à comparer ou une commande Git. Les favoris et dépôts récemment ouverts sont mémorisés localement. Un brouillon de commit reste disponible pendant les changements de dépôt au sein de la session. Le bandeau Git décrit le dernier état distant connu (Fetch l’actualise), le filtre des modifications est uniquement visuel et le bouton HEAD retrouve le commit courant.

## Outils Git avancés

- Le rebase interactif s’ouvre depuis l’historique, les branches, les actions rapides ou le menu. Choisissez une base, réordonnez les commits et conservez, fusionnez (squash/fixup) ou retirez-les. Un arbre de travail propre est requis, une branche de secours locale est créée avant toute réécriture, et les plages avec des commits de fusion sont refusées. En cas de conflit, reprendre via le flux normal ou annuler. Aucun push automatique.
- Dans Stash, sélectionnez une entrée pour examiner ses changements indexés, non indexés et fichiers non suivis avant d’appliquer ou retirer le stash.
- Comparez deux références Git (branches, tags et SHA) dans un outil en lecture seule ; inverser la comparaison ne modifie pas les références, l’index ni les fichiers.
- Réglages → Raccourcis pour voir ou modifier les combinaisons. Les raccourcis réservés et doublons sont refusés ; les indications contextuelles suivent vos réglages.

## Assistant de message de commit (optionnel)

Réglages → IA : choisir IA locale Asternod, OpenAI, Claude (API Anthropic, clé distincte dans le Trousseau macOS) ou un modèle Ollama installé sur le serveur local. Les API OpenAI et Anthropic sont distinctes des abonnements ChatGPT et Claude. Vous pouvez enregistrer une consigne personnalisée de nommage dans Réglages → IA (langue, conventions, préfixes, etc.). Elle complète le diff indexé et est visible dans l’aperçu avant chaque envoi. L’assistant est désactivé par défaut ; aucun abonnement Asternod, aucune requête en arrière-plan.

Dans le panneau Commit, le bouton ✨ ouvre l’aperçu modifiable de la requête. Le diff réel des fichiers indexés sert par défaut à générer le titre et sa description facultative, sans description à saisir. Désactivez son inclusion pour ne transmettre que les noms/statistiques ; vérifiez et retirez les données confidentielles avant l’envoi. OpenAI reçoit la requête directement (stockage désactivé dans la demande, politique fournisseur applicable) ; Claude reçoit la requête directement via Anthropic et selon sa politique applicable ; Ollama reçoit la requête sur 127.0.0.1, choisissez un modèle local et désactivez le cloud si nécessaire. Le résultat est un titre et une description modifiables ; vous restez seul responsable de la validation du commit. La langue de l’interface (Réglages → Général) est indépendante de la langue des messages de commit (Réglages → IA). Consultez [les mesures de performance](docs/PERFORMANCE.md).

## Récupération et historique des fichiers

Récupération Git (⌘6) affiche les mouvements récents de HEAD, y compris les commits devenus inaccessibles via la branche après un reset/rebase. Inspecter le commit ou créer une branche de secours locale sans remplacer la branche active ni modifier ses fichiers. Clic droit sur un fichier suivi → Historique du fichier : liste des commits jusqu'à 250, avec suivi des renommages et recherche.

## License

MIT © 2026 Quantiq Studio. Git is a trademark of Software Freedom Conservancy, Inc.

### IA locale Asternod (facultative)

Le [modèle Qwen2.5-Coder 1.5B Instruct Q4_K_M](https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF) (licence Apache 2.0, environ 1,12 Go) est un modèle tiers à poids ouverts, pas un modèle entraîné par Quantiq Studio. Dans Réglages → IA, installez explicitement le moteur llama.cpp via Homebrew si nécessaire puis téléchargez les poids vérifiés. Aucun téléchargement automatique. L’inférence s’effectue sur le Mac, sans compte API. Le prompt local distingue les lignes réellement modifiées du contexte et les consignes personnalisées. Si le français est demandé, une traduction locale bornée peut corriger un premier résultat anglais ; elle vérifie le préfixe, les nombres et les identifiants entre backticks avant de remplacer la proposition. Si la langue ne peut être confirmée, une alerte invite à relire ou relancer. Comme tout petit modèle, il peut se tromper : relisez toujours le diff et le message. Apple Silicon recommandé ; compatibilité Intel à vérifier.
