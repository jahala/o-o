#!/usr/bin/env bash
# Updates stale o-o documents from cron or launchd. See docs/scheduling.md.
#
#   scheduled-update.sh        update the documents on disk
#   scheduled-update.sh --pr   also push a branch and open a pull request;
#                              needs git, gh and a clone used for nothing else
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
docs="${OO_DOCS_DIR:-$root/example}"            # the folder with the documents
target="${OO_TARGET:-}"                         # one document, instead of every stale one
model="${OO_MODEL:-}"                           # a model, instead of the default
log="${OO_LOG:-$HOME/.o-o/update.log}"
env_file="${OO_ENV_FILE:-$HOME/.o-o/env}"       # may export ANTHROPIC_API_KEY
base="${OO_BASE_BRANCH:-main}"
open_pr=0
[[ "${1:-}" == "--pr" ]] && open_pr=1

# cron starts with almost no PATH, so claude would not be found.
export PATH="${OO_PATH:-$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin}"
# shellcheck source=/dev/null
[[ -f "$env_file" ]] && source "$env_file"

mkdir -p "$(dirname "$log")"
# The log keeps its last 5000 lines.
if [[ -f "$log" ]]; then tail -n 5000 "$log" > "$log.tmp" && mv "$log.tmp" "$log"; fi
exec >> "$log" 2>&1
say() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
# shellcheck disable=SC2329  # called by the trap below
report() {
  local code=$?
  if [[ $code -eq 0 ]]; then say "finished"; else say "FAILED (exit $code)"; fi
}
trap report EXIT

say "starting"
cd "$docs"
if [[ $open_pr -eq 1 ]]; then
  if [[ -n "$(git status --porcelain)" ]]; then
    say "the clone has uncommitted changes, so nothing was done"
    exit 1
  fi
  git checkout "$base"
  git pull --ff-only origin "$base"
fi

command=(bash index.o-o.html --update-all)
[[ -n "$target" ]] && command=(bash "$target")
[[ -n "$model" ]] && command+=(--model "$model")
updated=0
"${command[@]}" || updated=$?

# Documents that did update are published even when another one failed.
if [[ $open_pr -eq 1 && -n "$(git status --porcelain -- '*.o-o.html')" ]]; then
  stamp="$(date '+%Y%m%d-%H%M%S')"
  branch="oo/update-$stamp"
  git checkout -b "$branch"
  git add -- '*.o-o.html'
  changed="$(git diff --cached --name-only | sed 's/^/- /')"
  git commit -m "docs: scheduled o-o update $stamp"
  git push -u origin "$branch"
  gh pr create --base "$base" --head "$branch" --title "o-o: scheduled update $stamp" \
    --body "Updated documents:"$'\n'"$changed"$'\n\n'"Each document's changelog says what changed. Read the articles before merging."
  git checkout "$base"
fi
exit "$updated"
