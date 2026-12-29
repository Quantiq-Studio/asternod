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
