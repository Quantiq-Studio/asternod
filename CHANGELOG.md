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
