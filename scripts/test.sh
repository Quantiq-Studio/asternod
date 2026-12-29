#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
# Prevent real Git user config, hooks, aliases and credentials from affecting fixtures.
TEST_CONFIG=$(mktemp -d)
trap 'rm -rf "$TEST_CONFIG"' EXIT
export GIT_CONFIG_GLOBAL="$TEST_CONFIG/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_COUNT=0
export GIT_TEMPLATE_DIR="$TEST_CONFIG"
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
git config --global user.name "Fixture"
git config --global user.email "test@example.invalid"
git config --global commit.gpgsign false
git config --global core.hooksPath /dev/null
# Empty XDG config and explicit global config avoid user preferences.
export XDG_CONFIG_HOME="$TEST_CONFIG"
for test in Tests/*Smoke.swift; do
  name=$(basename "$test" .swift)
  xcrun swiftc -swift-version 5 -parse-as-library Sources/Localization.swift Sources/Git.swift Sources/Review.swift Sources/Partial.swift Sources/Graph.swift Sources/Discard.swift Sources/Explanation.swift Sources/Preferences.swift Sources/GitTooling.swift Sources/GitSafety.swift Sources/Timeline.swift Sources/CommitAssistant.swift Sources/Conflicts.swift Sources/ConflictPresentation.swift Sources/WorkspaceUX.swift Sources/InteractiveRebase.swift Sources/StashPreview.swift Sources/ReferenceComparison.swift Sources/Shortcuts.swift Sources/ManagedLocalAI.swift Sources/OnboardingState.swift "$test" -o "build/tests/$name"
  "build/tests/$name"
  if [[ "$name" == LocalizationSmoke ]]; then
    "build/tests/$name" -asternodUILanguage fr
    "build/tests/$name" -asternodUILanguage en
  fi
done
