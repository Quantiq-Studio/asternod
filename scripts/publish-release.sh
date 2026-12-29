#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=Quantiq-Studio/asternod
TAP=Quantiq-Studio/homebrew-asternod
VERSION=$(cat VERSION)
TAG="v$VERSION"
ZIP="Asternod-$VERSION-macos-universal.zip"
APP="$PWD/build/Asternod.app"
test -f "dist/$ZIP" && test -f "dist/$ZIP.sha256"
(cd dist && shasum -a 256 -c "$ZIP.sha256")
# Validate the actual archive, not just a build directory.
CHECK=$(mktemp -d); trap 'rm -rf "$CHECK"' EXIT
/usr/bin/ditto -x -k "dist/$ZIP" "$CHECK"
/usr/bin/codesign --verify --strict "$CHECK/Asternod.app"
/usr/bin/codesign -dv --verbose=4 "$CHECK/Asternod.app" 2>&1 | grep -q '^Authority=Developer ID Application:'
xcrun stapler validate "$CHECK/Asternod.app"
/usr/sbin/spctl --assess --type execute --verbose=2 "$CHECK/Asternod.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$CHECK/Asternod.app/Contents/Info.plist")" == "$VERSION" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$CHECK/Asternod.app/Contents/Info.plist")" == com.quantiqstudio.asternod ]]
/usr/bin/lipo -verify_arch arm64 x86_64 "$CHECK/Asternod.app/Contents/MacOS/Asternod"
SHA=$(awk '{print $1}' "dist/$ZIP.sha256")
# Only publish from the clean checked-in source currently on the organization main branch.
git diff --quiet && git diff --cached --quiet
[[ -z "$(git status --porcelain --untracked-files=normal)" ]]
COMMIT=$(git rev-parse HEAD)
[[ "$(gh api "repos/$REPO/commits/main" --jq .sha)" == "$COMMIT" ]]
# Release is immutable by version; refuse replacing any existing release or tag.
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then echo 'Release already exists; inspect it rather than overwriting.' >&2; exit 1; fi
if gh api "repos/$REPO/git/ref/tags/$TAG" >/dev/null 2>&1; then echo 'Tag already exists; inspect it.' >&2; exit 1; fi
gh release create "$TAG" "dist/$ZIP" "dist/$ZIP.sha256" --repo "$REPO" --target "$COMMIT" --title "Asternod $VERSION beta" --notes-file CHANGELOG.md --prerelease
# Verify remotely served binary before pointing Homebrew at it.
gh release download "$TAG" --repo "$REPO" --pattern "$ZIP" --dir "$CHECK/download"
[[ "$(shasum -a 256 "$CHECK/download/$ZIP" | awk '{print $1}')" == "$SHA" ]]
gh repo clone "$TAP" "$CHECK/tap"
mkdir -p "$CHECK/tap/Casks"
cat > "$CHECK/tap/Casks/asternod.rb" <<RUBY
cask "asternod" do
  version "$VERSION"
  sha256 "$SHA"
  url "https://github.com/Quantiq-Studio/asternod/releases/download/v#{version}/Asternod-#{version}-macos-universal.zip"
  name "Asternod"
  desc "Native local Git client for macOS"
  homepage "https://github.com/Quantiq-Studio/asternod"
  depends_on macos: :sonoma
  app "Asternod.app"
end
RUBY
cd "$CHECK/tap"
git add Casks/asternod.rb
git -c user.name='Quantiq Studio' -c user.email='quantiq-studio@users.noreply.github.com' -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -m "Publish Asternod $VERSION"
git push origin HEAD:main
