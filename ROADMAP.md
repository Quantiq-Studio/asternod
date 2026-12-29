# Asternod — direction produit et benchmark des clients Git

## Mise à jour 0.9.9 — démarrage et IA hors connexion
- Assistant de premier lancement, option de passer et revoir la configuration. IA locale facultative gérée par Asternod, moteur et modèle téléchargés uniquement sur action explicite.

## Mise à jour 0.9.8 — outils avancés et personnalisation
- Rebase interactif linéaire et branche de secours, aperçu des stashes, comparaison arbitraire en lecture seule ; raccourcis personnalisables et Claude.
- Restent à explorer : reword interactif, conservation des merges complexes, cherry-pick/revert, worktrees en création et vues de blame sans mutation implicite.

## Mise à jour 0.9.7 — navigation et clarté
- Palette de commandes clavier, favoris et récents, brouillons par dépôt durant la session, indication distincte de l’état distant, filtre des fichiers sans modification de l’index.
- Pistes suivantes : stash visuel, comparaison arbitraire de références, cherry-pick/revert avec gardes, worktrees en création et rebase interactif.

## Mise à jour 0.9.5 — atelier de fusion
- Inspiré des atouts de [GitKraken](https://help.gitkraken.com/gitkraken-desktop/branching-and-merging/), [VS Code](https://code.visualstudio.com/docs/sourcecontrol/merge-conflicts) et [Tower](https://www.git-tower.com/help/guides/branches-and-tags/merge-conflicts/mac) : comparaison des lignes alignées, navigation par fichier/bloc, aperçu du résultat sans marqueurs, provenance, disposition redimensionnable, validation et passage au fichier suivant.
- Tests sur merge et rebase synthétiques : sélection mixte dans l'ordre visuel, résultat de fichier entier, retouche manuelle et annulation de confirmation sans perte, indexation ciblée et reprise explicite de Git.
- Les titres IA utilisent le diff réellement indexé par défaut avec aperçu modifiable et envoi explicite ; aucun contenu non indexé n’entre dans le contexte.
- Les conflits binaires, changements de type/mode, filtres et encodages spécifiques restent traités dans l’éditeur externe.

## Audit du 29 décembre 2026

Le cœur doit rester local, rapide, natif et gratuit. Le but n’est pas d’ajouter toutes les fonctions des concurrents, mais de rendre les opérations fréquentes et risquées faciles à comprendre.

| Référence | Ce qui est pratique | Asternod |
| --- | --- | --- |
| [GitKraken Desktop](https://help.gitkraken.com/gitkraken-desktop/interface/) | Graphe, WIP, panneaux simultanés, commandes contextuelles | Disposition unifiée déjà présente ; améliorer la visibilité selon le contexte et la navigation clavier. |
| [Fork](https://fork.dev/) | Gestion des fichiers, historique par fichier, rebase visuel, reflog et conflits | Historique, récupération et éditeur de conflits texte dans le prochain lot ; rebase visuel à faire. |
| [Tower](https://www.git-tower.com/features/undo/) | Récupération et undo/redo des opérations locales, comparaison et conflit explicite | Reflog/branche de secours en première étape ; journal de sécurité transactionnel avant tout Undo généralisé. |
| [GitHub Desktop](https://docs.github.com/en/desktop/making-changes-in-a-branch/managing-worktrees-in-github-desktop) | Worktrees, raccourcis, switch et messages de commit simples | Liste de worktrees existante ; création sûre et profils de dépôts à développer. |
| [Sourcetree](https://www.sourcetreeapp.com/) | Navigation par dépôt et recherche, Git Flow et sous-modules | Recherche des commits chargés et branches existante ; recherche globale et tags/remotes à développer. |
| [GitKraken AI](https://help.gitkraken.com/gitkraken-desktop/gkd-gitkraken-ai/) | Titres de commits à partir du contenu indexé, choix du fournisseur | Assistant opt-in OpenAI/Ollama, aperçu modifiable avant requête, clés dans le Trousseau, aucun commit automatique. |

### Ordre de livraison recommandé
- P0 : précision des chemins Git (fichiers aux noms contenant des caractères glob), exactitude des renommages, sélection stable des stashes, gestion des états obsolètes et tests. Ne jamais modifier automatiquement un dépôt.
- P1 : historique fichier (avec renommages), recherche, reflog et branche de récupération ; assistant de titre de commit opt-in. Vérifier la régression sur Intel et Apple Silicon.
- P1 : éditeur guidé des conflits à trois entrées pour les fichiers texte UU/AA, choix de fichier complet, par bloc ou ligne, résultat modifiable en direct, vérification index/fichier et distinction merge/rebase. Les conflits binaires, ajout/suppression, renommage et modes différents restent à traiter séparément. Continuer/annuler restent séparés.
- P2 : recherche profonde des commits, blame, comparaison de deux références arbitraires, filtrage/tri des fichiers, raccourcis et actions contextuelles. Ouvrir dans l’éditeur ou le terminal en un clic.
- P2 : worktrees et groupes/favoris ; création locale sûre depuis une référence, aucun travail des agents déduit d'un nom de dossier. Cherry-pick/revert, amend explicite, tags/remotes.
- P3 : rebase interactif et journal de récupération fiable (ne pas promettre un undo du remote). Notifications PR/CI en lecture puis intégrations facultatives. Réglages d’accessibilité, localisation anglaise et tests de charge sur gros dépôts.

### Vérifications de qualité
- Opérations Git sur dépôts fictifs : noms littéraux, fichiers renommés, changements externes pendant une confirmation, conflits, dépôt sans commit, worktrees, Git SHA-256, Git LFS/sous-modules, annulation exacte.
- Interface : sélection/chargement au changement de dépôt, raccourcis, panneaux à petite/large fenêtre, contraste clair/sombre et navigation VoiceOver.
- Performance : mesurer les rafraîchissements sur grands dépôts et éviter les commandes Git répétées ; limiter les aperçus volumineux et afficher l’état de chargement.
- IA : désactivée initialement, clés privées uniquement dans le Trousseau, résumé des fichiers indexés par défaut, code optionnel et aperçu expurgé par l’utilisateur, aucune requête sans clic, aucune action Git confiée au modèle. Tester avec données synthétiques, sans réseau ni clé réelle.
- Distribution : compilation et tests sur les deux architectures, licence MIT, canal Homebrew, signature et notarisation indépendantes du Mac App Store.

# Asternod — comparaison fonctionnelle avec GitKraken Desktop
État vérifié le 29 décembre 2026. Objectif : logiciel macOS local, indépendant et adapté aux workflows de développement modernes. Les fonctionnalités ci-dessous sont une comparaison de périmètre, pas une copie de l'interface ni une promesse de remplacement complet de GitKraken.

## Déjà présent (0.9)
- Dépôts locaux : ajout, recherche, scan, sélection, compteurs de modifications et synchronisation.
- Branches locales/distantes : inspecter, comparer HEAD → branche sans checkout, créer, changer, merge, rebase non interactif.
- Git réseau : fetch explicite, pull fast-forward ou rebase, push d'une branche, force-with-lease avec garde-fous (GitHub réel et clés spécifiques à vérifier).
- Stash complet : push incluant non-suivis, apply, pop. Worktrees : liste et ouverture, pas encore création/suppression.
- Historique : graphe DAG fondé sur les parents réels, courbes et couleurs par voie, 250 commits par lot (5 000 maximum), recherche sur les commits chargés, branche active/toutes branches, refs, auteur/date/SHA, fichiers classés selon statut, nombre de lignes, comparaison par fichier, merge sur premier parent.
- Modifications : séparation index/travail/conflits, diff unifié ou côte à côte, indexer/désindexer fichier entier, sélection par bloc ou ligne modifiée d'un fichier texte suivi. Écarter une sélection nécessite une confirmation; vérification exacte du diff avant exécution. Abandon de fichier entier sécurisé, Corbeille macOS pour non-suivis ; explications binaires et classification des caches. Les fichiers nouveaux/supprimés, renommages, binaires, changements de mode, encodages non représentables et certains diffs spéciaux restent traités au niveau fichier.
- Conflits : détectés, résolution dans éditeur externe, indexation, continuer/annuler. (État historique 0.9 : pas encore d’éditeur interne ; ajouté dans 0.9.4 pour les conflits texte compatibles.)
- Thèmes système, clair et sombre, raccourcis, accès barre des menus, journal de sortie. Espace unifié branches/graphe/fichiers, panneaux redimensionnables persistants, mode fichier agrandi.
- Moteur Git local : conserve Git config et hooks du dépôt, ne désactive ni signature ni authentification de l'utilisateur ; aucune opération d'écriture automatique.

- Réglages natifs (apparence, densité, disposition, graphe, diff, actualisation, éditeur externe), choix de Git installé, configuration locale/globale ciblée, clone et init, cask Homebrew local avec archive vérifiée.

## Priorité 1 : revue du travail des agents et fin du flux Git quotidien
1. Éditeur de fusion à trois entrées (base, côté courant, entrant), résultat éditable et choix par bloc. Distinguer strictement merge/rebase, binaire, conflits ajout/suppression, renommage. Sauvegarder le résultat uniquement à confirmation, vérifier état du fichier avant écriture.
2. Historique d'un fichier, blame ligne par ligne, recherche au-delà des commits chargés, navigation vers commit et comparaison de deux commits.
3. Cherry-pick/revert d'un commit ou plusieurs, amend avec avertissement si déjà poussé. Reset soft/mixed/hard séparés, garde-fous, aperçu et journal ; pas de réécriture automatique.
4. Worktrees : création et inspection locale des sessions Claude/Codex (ne pas déduire qu'un agent travaille du seul nom d'un dossier). Groupes de dépôts, onglets, favoris, commandes fetch multi-dépôts et terminal/IDE externe.
5. Gestion stash par fichier et prévisualisation, patch export/import avec contrôle, sélection de multiples fichiers.

## Priorité 2 : fonctions Git avancées
- Rebase interactif : pick, reorder, reword, squash, fixup, drop ; simulation et sauvegarde des références avant réécriture.
- Undo/redo fiable local et journal de récupération/reflog ; ne pas promettre d'annuler un push ou une suppression sans vérifier sa réversibilité.
- Remotes/upstream, tags et releases, renommer/supprimer branches avec garde-fous, masquage/solo de références individuelles.
- PR GitHub (lecture des PR/CI, liens, création/merge sous confirmation), Gitflow optionnel, intégration Jira optionnelle.
- Signatures, Git LFS, submodules et hooks : exposer les diagnostics sans modifier les configurations globales ni activer des téléchargements automatiques non demandés.

## Priorité 3 : confort ou fonctions distinctes du cœur local
- Palette de commandes, disposition et colonnes configurables, profils, raccourcis, éditeur intégré, comparaison d'images et fichiers Markdown, détection de conflits potentiels.
- Fonctions cloud/équipes/IA, workspaces partagés, stacks de PR et tableaux de review : facultatives et explicitement séparées, pas de service ni d'abonnement à ajouter sans demande.

## Sources officielles GitKraken
- [Fonctions de gestion des dépôts](https://help.gitkraken.com/gitkraken-desktop/desktop-working-with-repositories/)
- [Staging par lignes/blocs](https://help.gitkraken.com/gitkraken-desktop/staging/)
- [Diff, blame, historique, comparaison et patches](https://help.gitkraken.com/gitkraken-desktop/diff/)
- [Rebase interactif](https://help.gitkraken.com/gitkraken-desktop/interactive-rebase/)
- [Branches, merge et outil de résolution](https://help.gitkraken.com/gitkraken-desktop/branching-and-merging/)
- [Cherry-pick](https://help.gitkraken.com/gitkraken-desktop/cherrypick/) · [Commits, amend/reset/revert/restore](https://help.gitkraken.com/gitkraken-desktop/commits/) · [Undo/redo](https://help.gitkraken.com/gitkraken-desktop/undo-and-redo/)
- [Worktrees](https://help.gitkraken.com/gitkraken-desktop/worktrees/) · [Workspaces](https://help.gitkraken.com/gitkraken-desktop/workspaces/)
- [PR](https://help.gitkraken.com/gitkraken-desktop/pull-requests/) · [Recherche de commits](https://help.gitkraken.com/gitkraken-desktop/search/) · [Palette de commandes](https://help.gitkraken.com/gitkraken-desktop/command-palette/)
- [Stash](https://help.gitkraken.com/gitkraken-desktop/stashing/) · [Tags](https://help.gitkraken.com/gitkraken-desktop/tags/) · [Submodules](https://help.gitkraken.com/gitkraken-desktop/submodules/) · [Git LFS](https://help.gitkraken.com/gitkraken-desktop/git-lfs/)
- [Revue des changements d’agents](https://help.gitkraken.com/gitkraken-desktop/review-and-undo-agent-changes/) · [Prévention de conflits](https://help.gitkraken.com/gitkraken-desktop/conflict-prevention/)

