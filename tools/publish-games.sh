#!/bin/bash
# Builds clean copies of the main page and the game branches for the public repository:
# third-party reference images and personal email addresses are removed from every commit.
# Local branches are never changed.
#   tools/publish-games.sh build   build the branches in a temporary clone and check them
#   tools/publish-games.sh push    build, check, then update main and game/* on GitHub
# The result is the same on every run, so later pushes only add new commits.
set -euo pipefail
export LC_ALL=C FILTER_BRANCH_SQUELCH_WARNING=1
URL=git@github.com:IliaAdushev/roblox-product-portfolio.git
# The portfolio repository has its own deploy key
export GIT_SSH_COMMAND="ssh -F /dev/null -i $HOME/.ssh/roblox_portfolio -o IdentitiesOnly=yes -o BatchMode=yes"
export MAIL=240983648+IliaAdushev@users.noreply.github.com
REPO=$(cd "$(git rev-parse --git-common-dir)" && pwd)
OUT=${OUT:-$(mktemp -d)/games}
BRANCHES="main=claude/grimforge-pm-handoff-062b66
game/grimforge=claude/grimforge-pm-design-7fae27
game/tile-runner=claude/tile-runner-game-12cb97
game/hungry-hole=claude/roblox-expanding-hole-mode-4d9c12
game/mountain-car-climb=claude/recursing-villani-694c95
game/feudal=claude/roblox-mordhau-mvp-db72c6
game/blocky-combat=claude/roblox-blocky-combat-07d8ec"
# Paths that must not be published
export DENY='^(grimforge|tile-runner)/pm/refs/.*\.(png|jpe?g|webp|gif)$|^grimforge/pm/choices/(ilya_pick_.*|SK2-light-compare\.jpg)$|^grimforge/studio/|^tile-runner/docs/ref/.*\.pdf$|^hole/docs/ref/|^hole/docs/models-v6-vs-refs\.png$|^hole/thumbnail_refs/(ref|char_|_)'

build() { # one branch, in its own clone so that branches can run in parallel
  local name=$1 src=$2 dir=$OUT/$1
  mkdir -p "$(dirname "$dir")"
  git clone -q --shared --bare --single-branch -b "$src" "$REPO" "$dir"
  cd "$dir"
  git filter-branch -f --env-filter 'export GIT_AUTHOR_EMAIL=$MAIL GIT_COMMITTER_EMAIL=$MAIL' --index-filter \
    'git ls-files | grep -E "$DENY" | tr "\n" "\0" | xargs -0 git update-index --force-remove -- 2>/dev/null || true' \
    -- "$src" >/dev/null 2>"$dir.log" || { cat "$dir.log"; return 1; }
  local mails; mails=$(git log --format='%ae%n%ce' "$src" | grep -vcxF "$MAIL" || true)
  local bad; bad=$(git log --format= --name-only --diff-filter=AMR "$src" | grep -cE "$DENY" || true)
  echo "$name: $(git rev-list --count "$src") commits, $(git ls-tree -r --name-only "$src" | wc -l | tr -d ' ') files, blocked left: $bad, other emails: $mails"
  [ "$bad" = 0 ] && [ "$mails" = 0 ]
}

mkdir -p "$OUT"; pids=()
while IFS='=' read -r name src; do ( build "$name" "$src" ) & pids+=($!); done <<<"$BRANCHES"
for p in "${pids[@]}"; do wait "$p"; done
if [ "${1:-build}" = push ]; then
  while IFS='=' read -r name src; do
    old=$(git ls-remote "$URL" "refs/heads/$name" </dev/null | cut -f1)
    git -C "$OUT/$name" push -q --force-with-lease="refs/heads/$name:$old" "$URL" "$src:refs/heads/$name" </dev/null
    echo "pushed $name"
  done <<<"$BRANCHES"
fi
echo "built in $OUT"
