# Asternod 0.9.16 — discoverable icon controls

- Bilingual native hover help and accessible names for icon-only Git commands, history search/navigation, filters, repository actions, diff staging, conflict and stash tools. Interactive rebase explains why it is unavailable; configured shortcuts appear when active. No change to Git command behavior.

# Asternod 0.9.15 — repository access recovery

- Git subprocesses start from a safe directory, then enter the selected repository explicitly. Local access failures show a bilingual recovery view with folder authorization, macOS Files & Folders settings and read-only retry. Background polling pauses for denied repositories; interrupted mutations are never replayed. A stable signed build remains necessary to reduce macOS permission prompts across updates.

# Asternod 0.9.14 — branch navigation and last commit

- The branch inspector shows the selected local or remote ref’s actual last commit date, author, short SHA and subject as soon as the tip is resolved. Clicking a branch centers the graph on that exact commit, extending the bounded history if necessary or showing its focused ancestry if outside the current scope. No checkout or modification to the repository; return to the regular graph explicitly.

# Asternod 0.9.13 — selectable historical diffs

- Click to toggle multiple individual lines, Shift-click a range, or Command-click non-adjacent lines in unified and side-by-side file diffs. The selection toolbar and contextual menus copy code without markers, excerpts with diff markers, additions, deletions or the displayed diff. Historical review stays read-only; partial staging remains a separate working-tree action. French and English labels.

# Asternod 0.9.12 — performance and bilingual interface

- Lower-cost Git snapshots, lightweight repository summaries, precise graph invalidation, cached diff parsing and partial previews, and paused background refresh when the workspace is not visible. Large graph layout is faster and retains less memory.
- Adaptive local AI context sizing and bounded CPU threads reduce peak memory without truncating the prompt. No model or settings migration required.
- Interface language setting (French or English), independent of commit-message language. Localized workspace, settings, menus, onboarding, Git actions and diagnostics; user content and Git protocol values remain unchanged. macOS-owned menu items use the OS language.

# Asternod 0.9.11 — stronger local commit prompts

- Dedicated, concise prompts for staged changes; distinguish added/removed lines from context and give custom naming guidelines priority. French requests can use a bounded local translation pass with prefix, numeric and code-span checks; retain the original suggestion with a language warning if translation is not validated. Real offline regression fixtures cover English, French and an explicit ticket-prefix override.

# Asternod 0.9.10 — real local inference compatibility

- Fix llama.cpp 1.2 compatibility: preserve generated tokens, recognize its exact trailing end-of-text marker without weakening JSON validation, enforce the default Conventional Commits structure without overriding custom guidelines, and clarify structured commit output. Add opt-in real-model regression tests on synthetic changes. The lightweight model can still miss language/style preferences; always review suggestions.

# Asternod 0.9.9 — guided setup and optional offline AI

- Fresh-install onboarding with Git detection/configuration, repository import/clone, optional AI provider and keyboard shortcut guidance. Existing installations are not interrupted; reopen the assistant from Settings or the Repository menu.
- Optional Asternod-managed local inference: pinned Qwen2.5-Coder 1.5B Instruct Q4_K_M weights (Apache 2.0, ~1.12 GB), explicit guided engine installation and model download with disk-space and SHA-256 verification. Local llama.cpp processing, no cloud account or token; no automatic download and no background inference. The existing remote and Ollama providers remain available.

# Asternod 0.9.8 — advanced Git tools and personalization

- Visual interactive rebase: choose a base, reorder commits, pick/squash/fixup/drop, validate a pinned plan, create a recovery branch, and resolve or abort conflicts using the existing workflow. Linear histories only; no automatic push.
- Immutable stash preview with staged, unstaged and untracked layers, literal per-file diffs, renames and binary indicators. Existing guarded apply/pop remains explicit.
- Read-only two-reference comparison (branches, tags, commits) with both SHAs pinned, ahead/behind, file status and diffs; swap direction without checking out.
- Claude via the Anthropic API, isolated API key in macOS Keychain, configurable model and explicit reviewed request. OpenAI and local Ollama remain available.
- Configurable keyboard shortcuts with collision detection, persistent local settings, and contextual key hints.

# Asternod 0.9.7 — workspace navigation and sync clarity

- Native quick actions (⌘K) to search repositories, branches and commands; favorite and recent repositories persist locally. Draft commit text is preserved while switching between repositories in the same session.
- Explicit remote-tracking state, contextual Fetch/Pull/Push availability and clear protected-force-push wording. Jump to HEAD and search the graph without navigating on every keystroke.
- Filter working files by name or path without changing the index or commit scope.

# Asternod 0.9.6 — commit messages and naming guidelines

- Separate required subject and optional multiline body, with editable AI-generated suggestions for both and descriptions visible in commit history.
- Persistent custom commit naming guidelines in AI settings, with a visible pre-send preview. Both supported providers receive the guidelines separately from the actual staged changes; the default behavior is unchanged when empty.

# Asternod 0.9.5 — merge workbench

- Integrated conflict workbench: file and block navigator, aligned side-by-side changes, real unambiguous source line numbers, context, syntax coloring, and live active-block output with source provenance. Select individual lines in visual order, validate them, compare full versions, or edit the exact resulting file.
- Switch between output below and beside the comparison; save and move directly to the next unresolved file. Cancellation preserves the current draft. Unresolved markers are blocked for manual staging and staging all during conflicts.
- Commit assistant now analyzes the actual staged diff by default (editable preview and explicit send remain mandatory); no description is required.
- Split Git setup alert expressions for older Swift compiler compatibility.

# Asternod 0.9.4 — workflow and safety

- Native conflict editor: base/current/incoming, choose entire files, conflict blocks or individual lines, live editable result in the main window, guarded stage and explicit separate continue/abort. Special conflicts use the external editor.
- File-level history with rename tracking and local reflog recovery, creating a new reference without switching the working tree.
- Literal Git paths for staging, unstaging, diffs and commit review; renamed paths unstaged together; stale stash selections rejected.
- Optional staged-only commit title assistant with explicit editable preview, OpenAI or local Ollama; keys in macOS Keychain; no automatic commit or background transmission.

# Asternod 0.9.3 — compatibility fix

- Split the Git configuration SwiftUI form into smaller views to avoid compiler type-check timeouts on older Xcode toolchains. Git configuration behavior is unchanged.

# Asternod 0.9.2 — public beta

- Original constellation identity, native macOS app and optional menu bar access.
- Unified branches, commit graph, local changes, inspector and file diffs; adjustable panes and configurable settings.
- Git discovery, clone, init, scope-specific configuration, staging at file/hunk/line level, commits, merge, rebase, stash, sync and guarded discard.
- No account, telemetry or subscription. Git operations use installed Git and existing credentials; no automatic network sync.
- Public source release under the MIT license by Quantiq Studio. Binary distribution requires Developer ID signing and Apple notarization.

Known limitations: French interface; internal three-way conflict editor not yet included; beta software, back up important work before destructive Git operations. Intel CI execution must succeed before claiming tested compatibility.
