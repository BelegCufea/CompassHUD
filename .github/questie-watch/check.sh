#!/usr/bin/env bash
# Questie watch: checks Questie's master branch once a week (workflow .github/workflows/questie-watch.yml)
# for the two things that matter to CompassHUD's Questie markers (Markers/Questie.lua):
#   - the Questie internals it reads are gone or changed (Questie said it may make its internals private);
#   - Questie.API has new (or removed) names, e.g. the read-only icon list discussed in
#     https://github.com/openmap-world/openmap/issues/773, which would replace those internals.
# It only READS Questie's repository. The one thing it writes is an issue in CompassHUD itself
# (REPO below, fixed), and only when something changed and no such issue is open yet.
# DRY_RUN=1 prints the findings and opens nothing.
set -euo pipefail
export LC_ALL=C

UPSTREAM=Questie/Questie
REPO=BelegCufea/CompassHUD
HERE=$(cd "$(dirname "$0")" && pwd)
BASELINE="$HERE/api-names.txt"
TITLE="Questie watch: Questie changed what CompassHUD's Questie markers use"

fetch() { gh api "repos/$UPSTREAM/contents/$1?ref=master" -H "Accept: application/vnd.github.raw" 2>/dev/null; }

problems=()

# A Questie file must still contain each of the given texts.
check_file() {
    local file=$1 text needle
    shift
    if ! text=$(fetch "$file"); then
        problems+=("\`$file\` is gone (moved or deleted).")
        return
    fi
    for needle in "$@"; do
        grep -qF -- "$needle" <<<"$text" || problems+=("\`$file\` no longer contains \`$needle\`.")
    done
}

# What Markers/Questie.lua reads: QuestieLoader:ImportModule("QuestieMap"), its questIdFrames and
# manualFrames, and on each icon frame miniMapIcon, UiMapID and data.Type.
check_file Modules/Libs/QuestieLoader.lua 'function QuestieLoader:ImportModule('
check_file Modules/Map/QuestieMap.lua \
    'QuestieMap.questIdFrames = {}' \
    'QuestieMap.manualFrames = {}' \
    'iconMinimap.miniMapIcon = true' \
    'icon.UiMapID =' \
    'data.Type = "manual"'

# Questie.API names in Public/*.lua (not the tests), compared with api-names.txt.
new="" gone=""
if files=$(gh api "repos/$UPSTREAM/contents/Public?ref=master" \
        --jq '.[] | select(.name | endswith(".lua")) | select(.name | endswith(".test.lua") | not) | .path' 2>/dev/null); then
    names=$(for f in $files; do fetch "$f" || true; done \
        | grep -oE 'Questie\.API\.[A-Za-z_][A-Za-z0-9_]*' | cut -d. -f3 | sort -u)
    new=$(comm -13 <(sort -u "$BASELINE") <(printf '%s\n' "$names"))
    gone=$(comm -23 <(sort -u "$BASELINE") <(printf '%s\n' "$names"))
else
    problems+=("Questie's \`Public\` folder (its API) is gone or could not be read.")
fi

if [ ${#problems[@]} -eq 0 ] && [ -z "$new" ] && [ -z "$gone" ]; then
    echo "Questie watch: nothing changed."
    exit 0
fi

body="Questie's \`master\` branch changed something CompassHUD's Questie markers depend on (found by the weekly Questie watch, \`.github/questie-watch/check.sh\`)."
if [ ${#problems[@]} -gt 0 ]; then
    body+=$'\n\n## Internals CompassHUD reads are gone or changed\n\nThe Questie markers (`Markers/Questie.lua`) will probably stop showing once this reaches a Questie release.\n'
    for p in "${problems[@]}"; do body+=$'\n- '"$p"; done
fi
if [ -n "$new" ]; then
    body+=$'\n\n## New in Questie.API\n\nMaybe the public icon list that could replace the internals:\n'
    while read -r n; do body+=$'\n- `Questie.API.'"$n"'`'; done <<<"$new"
fi
if [ -n "$gone" ]; then
    body+=$'\n\n## Removed from Questie.API\n'
    while read -r n; do body+=$'\n- `Questie.API.'"$n"'`'; done <<<"$gone"
fi
body+=$'\n\n## What to do\n\nAsk Claude in the CompassHUD project to look at this issue. Once CompassHUD is updated, `.github/questie-watch/check.sh` and `api-names.txt` are updated to match, and the issue can be closed. Closed without that, it comes back the next week.'

echo "$body"
if [ "${DRY_RUN:-}" = "1" ]; then
    echo "(DRY_RUN: no issue opened)"
    exit 0
fi

open=$(gh issue list --repo "$REPO" --state open --search "\"$TITLE\" in:title" --json number,title \
    --jq ".[] | select(.title == \"$TITLE\") | .number" | head -n1)
if [ -n "$open" ]; then
    echo "Issue #$open is still open, nothing new opened."
    exit 0
fi
gh issue create --repo "$REPO" --title "$TITLE" --body "$body"
