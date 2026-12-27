#!/usr/bin/env bash
# Typecheck TypeScript projects Claude edited, before it finishes a turn.
#   typecheck.sh mark  -> PostToolUse(Write|Edit): remember the tsconfig dir of each edited .ts/.tsx file
#   typecheck.sh check -> Stop: run `tsc --noEmit` in remembered dirs; on errors exit 2 so Claude fixes them
# No jq dependency. Gives up after 3 failed rounds per session to avoid loops.

mode="$1"
input=$(cat)
session=$(printf '%s' "$input" | sed -nE 's/.*"session_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)
state="${TMPDIR:-/tmp}/claude-typecheck-${session:-default}"

find_up() { # find_up <start_dir> <relative_path> -> prints dir containing it
  local d="$1"
  while [ -n "$d" ] && [ "$d" != "/" ]; do
    [ -e "$d/$2" ] && { printf '%s\n' "$d"; return 0; }
    d=$(dirname "$d")
  done
  return 1
}

if [ "$mode" = "mark" ]; then
  file=$(printf '%s' "$input" | sed -nE 's/.*"file_path"[[:space:]]*:[[:space:]]*"([^"]+\.(ts|tsx|mts|cts))".*/\1/p' | head -1)
  [ -z "$file" ] && exit 0
  case "$file" in */node_modules/*|*/_generated/*) exit 0 ;; esac
  dir=$(find_up "$(dirname "$file")" tsconfig.json) || exit 0
  grep -qxF "$dir" "$state.dirs" 2>/dev/null || printf '%s\n' "$dir" >> "$state.dirs"
  exit 0
fi

if [ "$mode" = "check" ]; then
  [ -s "$state.dirs" ] || exit 0
  dirs=$(cat "$state.dirs"); rm -f "$state.dirs"
  failed=0; report=""
  while IFS= read -r dir; do
    [ -d "$dir" ] || continue
    bin=$(find_up "$dir" node_modules/.bin/tsc) || continue
    out=$(cd "$dir" && timeout 150 "$bin/node_modules/.bin/tsc" --noEmit --pretty false -p . 2>&1)
    if [ $? -ne 0 ]; then
      failed=1
      report+="TypeScript errors in $dir:"$'\n'"$(printf '%s\n' "$out" | head -40)"$'\n'
    fi
  done <<< "$dirs"

  if [ $failed -eq 0 ]; then rm -f "$state.tries"; exit 0; fi
  tries=$(( $(cat "$state.tries" 2>/dev/null || echo 0) + 1 ))
  if [ $tries -gt 3 ]; then rm -f "$state.tries"; exit 0; fi
  echo "$tries" > "$state.tries"
  printf '%s\nFix these type errors before finishing (attempt %s/3).\n' "$report" "$tries" >&2
  exit 2
fi
