# Asternod — comparaison fonctionnelle avec GitKraken Desktop
État vérifié le 29 décembre 2026. Objectif : logiciel macOS local, indépendant et adapté aux workflows de développement modernes. Les fonctionnalités ci-dessous sont une comparaison de périmètre, pas une copie de l'interface ni une promesse de remplacement complet de GitKraken.

## Déjà présent (0.9)
- Dépôts locaux : ajout, recherche, scan, sélection, compteurs de modifications et synchronisation.
- Branches locales/distantes : inspecter, comparer HEAD → branche sans checkout, créer, changer, merge, rebase non interactif.
- Git réseau : fetch explicite, pull fast-forward ou rebase, push d'une branche, force-with-lease avec garde-fous (GitHub réel et clés spécifiques à vérifier).
- Stash complet : push incluant non-suivis, apply, pop. Worktrees : liste et ouverture, pas encore création/suppression.
- Historique : graphe DAG fondé sur les parents réels, courbes et couleurs par voie, 250 commits par lot (5 000 maximum), recherche sur les commits chargés, branche active/toutes branches, refs, auteur/date/SHA, fichiers classés selon statut, nombre de lignes, comparaison par fichier, merge sur premier parent.
- Modifications : séparation index/travail/conflits, diff unifié ou côte à côte, indexer/désindexer fichier entier, sélection par bloc ou ligne modifiée d'un fichier texte suivi. Écarter une sélection nécessite une confirmation; vérification exacte du diff avant exécution. Abandon de fichier entier sécurisé, Corbeille macOS pour non-suivis ; explications binaires et classification des caches. Les fichiers nouveaux/supprimés, renommages, binaires, changements de mode, encodages non représentables et certains diffs spéciaux restent traités au niveau fichier.
- Conflits : détectés, résolution dans éditeur externe, indexation, continuer/annuler. Pas encore d'éditeur de fusion interne.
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

