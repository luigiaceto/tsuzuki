#!/bin/sh
# Publishes a new release on GitHub: ./scripts/release.sh 0.3.0
# Checks the repo, runs the tests, lets you write the notes, then tags, builds the DMG and uploads it.
set -eu
cd "$(dirname "$0")/.."

VERSION=${1:-}
TAG="v$VERSION"
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Uso: ./scripts/release.sh 0.3.0"; exit 1; }
command -v gh > /dev/null || { echo "Serve la GitHub CLI: brew install gh"; exit 1; }

# the release must match what is on GitHub: nothing uncommitted, nothing unpushed
[ -z "$(git status --porcelain)" ] || { echo "Ci sono modifiche senza commit."; exit 1; }
git fetch --quiet --tags origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || { echo "Il branch non è allineato con GitHub: fai push (o pull) prima."; exit 1; }
! git rev-parse -q --verify "refs/tags/$TAG" > /dev/null || { echo "Il tag $TAG esiste già."; exit 1; }

echo "→ Test"
mkdir -p build
swift test > build/test.log 2>&1 || { tail -20 build/test.log; echo "Test falliti: release annullata."; exit 1; }
tail -1 build/test.log

# notes: what changed since the last release, to rewrite in your words
LAST=$(git describe --tags --abbrev=0 2>/dev/null || true)
NOTES=$(mktemp -t tsuzuki-notes)
{
    echo "## Novità"
    echo
    git log --pretty='- %s' ${LAST:+"$LAST"..HEAD}
    echo
    echo "## Installazione"
    echo
    echo "1. Scarica \`Tsuzuki-$VERSION.dmg\` qui sotto e aprilo."
    echo "2. Trascina Tsuzuki su *Applicazioni* e sostituisci la versione precedente: watchlist e preferiti restano."
    echo "3. Al primo avvio macOS blocca l'app, perché non è firmata con un account sviluppatore. Vai in **Impostazioni di Sistema → Privacy e sicurezza** e premi **Apri comunque** accanto a Tsuzuki."
    echo
    echo "**Requisiti:** Mac con Apple Silicon e macOS 26 o successivo."
} > "$NOTES"
echo "→ Scrivi le note della release, salva e chiudi l'editor"
${EDITOR:-nano} "$NOTES"
grep -q '[^[:space:]]' "$NOTES" || { echo "Note vuote: release annullata."; exit 1; }

# the tag first: bundle.sh reads the app version from it. If a later step fails, the local tag goes away again
git tag -a "$TAG" -m "Tsuzuki $VERSION"
trap 'git tag -d "$TAG" > /dev/null 2>&1; echo "Release annullata: tag $TAG rimosso."' EXIT

echo "→ DMG"
./scripts/dmg.sh
DMG="build/Tsuzuki-$VERSION.dmg"
cp build/Tsuzuki.dmg "$DMG"
hdiutil verify "$DMG" > /dev/null 2>&1 || { echo "DMG non valido."; exit 1; }
printf '\nSHA-256 del `.dmg`: `%s`\n' "$(shasum -a 256 "$DMG" | cut -d' ' -f1)" >> "$NOTES"

echo "→ Pubblico $TAG"
git push --quiet origin "$TAG"
trap - EXIT # the tag is on GitHub now: keep it even if the upload below fails, and retry with gh release create
gh release create "$TAG" "$DMG" --title "Tsuzuki $VERSION" --notes-file "$NOTES"
rm -f "$NOTES"
