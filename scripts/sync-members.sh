#!/usr/bin/env bash
# Keep one submodule folder per skill fork of $OWNER.
# Member = a fork whose name contains "skil" (any case), plus include.txt, minus exclude.txt.
# Submodules are added as gitlinks straight from the API, so nothing is cloned:
# the hub stays a few KB however large the skills get.
set -euo pipefail
OWNER="${OWNER:-moses-y}"
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

gh api --paginate "users/$OWNER/repos?type=owner&per_page=100" \
  --jq '.[] | select(.fork) | .name' > $T/forks.txt
{ grep -i 'skil' $T/forks.txt || true; grep -v '^\s*#' include.txt || true; } \
  | grep -v '^\s*$' | sort -u | grep -vxFf <(grep -v '^\s*#' exclude.txt; echo '') > $T/members.txt || true

: > .gitmodules
while read -r name; do
  [ "$name" = "skills-hub" ] && continue
  branch=$(gh api "repos/$OWNER/$name" --jq .default_branch) || continue
  sha=$(gh api "repos/$OWNER/$name/commits/$branch" --jq .sha) || continue
  printf '[submodule "%s"]\n\tpath = %s\n\turl = https://github.com/%s/%s.git\n\tbranch = %s\n' \
    "$name" "$name" "$OWNER" "$name" "$branch" >> .gitmodules
  git update-index --add --cacheinfo "160000,$sha,$name"
done < $T/members.txt

# Drop members that left (fork deleted, renamed or excluded).
git ls-files -s | awk '$1=="160000"{print $4}' | { grep -vxFf $T/members.txt || true; } \
  | xargs -r git rm -q --cached

{
  echo "# skills-hub"
  echo
  echo "Every agent-skill fork of [$OWNER](https://github.com/$OWNER), one folder each, as git submodules."
  echo "Maintained by \`scripts/sync-members.sh\` (daily). Add a fork without \"skil\" in its name to \`include.txt\`, remove one with \`exclude.txt\`."
  echo
  echo "Clone with \`git clone --recurse-submodules\`, or \`git submodule update --init <folder>\` for just one."
  echo
  echo "| Skill | Fork |"; echo "|---|---|"
  while read -r n; do [ "$n" = skills-hub ] || echo "| [\`$n\`]($n) | [$OWNER/$n](https://github.com/$OWNER/$n) |"; done < $T/members.txt
  echo; echo "$(grep -cv '^skills-hub$' $T/members.txt) members."
} > README.md
git add .gitmodules README.md
