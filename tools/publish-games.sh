#!/bin/bash
# Builds clean copies of the game branches for GitHub: third-party reference images are
# removed from every commit. Local branches are never changed.
#   tools/publish-games.sh build   build the branches in a temporary clone and check them
#   tools/publish-games.sh push    build, check, then update game/* on GitHub
# The result is the same on every run, so later pushes only add new commits.
set -euo pipefail
export LC_ALL=C FILTER_BRANCH_SQUELCH_WARNING=1
BASE=df909f5
REPO=$(cd "$(git rev-parse --git-common-dir)" && pwd)
OUT=${OUT:-$(mktemp -d)/games}
GAMES="grimforge=claude/grimforge-pm-design-7fae27
tile-runner=claude/tile-runner-game-12cb97
hungry-hole=claude/roblox-expanding-hole-mode-4d9c12
mountain-car-climb=claude/recursing-villani-694c95
feudal=claude/roblox-mordhau-mvp-db72c6
blocky-combat=claude/roblox-blocky-combat-07d8ec"
# Paths that must not be published
export DENY='^(grimforge|tile-runner)/pm/refs/.*\.(png|jpe?g|webp|gif)$|^grimforge/pm/choices/(ilya_pick_.*|SK2-light-compare\.jpg)$|^grimforge/studio/|^tile-runner/docs/ref/.*\.pdf$|^hole/docs/ref/|^hole/docs/models-v6-vs-refs\.png$|^hole/thumbnail_refs/(ref|char_|_)'

build() { # one game, in its own clone so that games can run in parallel
  local name=$1 src=$2 dir=$OUT/$1
  git clone -q --shared --bare --single-branch -b "$src" "$REPO" "$dir"
  cd "$dir"
  git filter-branch -f --index-filter \
    'git ls-files | grep -E "$DENY" | tr "\n" "\0" | xargs -0 git update-index --force-remove -- 2>/dev/null || true' \
    -- "$BASE..$src" >/dev/null 2>"$dir.log" || { cat "$dir.log"; return 1; }
  local bad; bad=$(git log --format= --name-only --diff-filter=AMR "$BASE..$src" | grep -cE "$DENY" || true)
  echo "$name: $(git rev-list --count "$BASE..$src") commits, $(git ls-tree -r --name-only "$src" | wc -l | tr -d ' ') files, blocked left: $bad"
  [ "$bad" = 0 ]
}

mkdir -p "$OUT"; pids=()
while IFS='=' read -r name src; do ( build "$name" "$src" ) & pids+=($!); done <<<"$GAMES"
for p in "${pids[@]}"; do wait "$p"; done
if [ "${1:-build}" = push ]; then
  url=$(git remote get-url origin)
  while IFS='=' read -r name src; do
    old=$(git ls-remote "$url" "refs/heads/game/$name" </dev/null | cut -f1)
    git -C "$OUT/$name" push -q --force-with-lease="refs/heads/game/$name:$old" "$url" "$src:refs/heads/game/$name" </dev/null && echo "pushed game/$name"
  done <<<"$GAMES"
fi
echo "built in $OUT"
