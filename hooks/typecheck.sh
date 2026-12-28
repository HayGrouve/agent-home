#!/usr/bin/env bash
# Typecheck TypeScript projects Claude edited, before it finishes a turn.
#   typecheck.sh mark  -> PostToolUse(Write|Edit): remember the tsconfig dir of each edited .ts/.tsx file
#   typecheck.sh check -> Stop: run `tsc --noEmit` in remembered dirs; on errors exit 2 so Claude fixes them
# Failing projects are checked again until they pass. After 3 failed rounds in a
# row the turn may end anyway, and the user is told. No jq dependency.

mode="$1"
input=$(cat)
session=$(printf '%s' "$input" | sed -nE 's/.*"session_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)
state="${TMPDIR:-/tmp}/claude-typecheck-${session:-default}"
# Seconds, for one tsc and for the whole run. The Stop hook is killed after 300.
tsc_limit="${TYPECHECK_TSC_LIMIT:-150}"
total_limit="${TYPECHECK_TOTAL_LIMIT:-280}"

find_up() { # find_up <start_dir> <relative_path> -> prints dir containing it
  local d="$1"
  while [ -n "$d" ] && [ "$d" != "/" ]; do
    [ -e "$d/$2" ] && { printf '%s\n' "$d"; return 0; }
    d=$(dirname "$d")
  done
  return 1
}

# Prints the "references" paths of a tsconfig, which is JSON with comments.
references() { # references <config>
  tr '\n' '\r' < "$1" |
    LC_ALL=C grep -aoE '"([^"\\]|\\.)*"|//[^'$'\r'']*|/\*([^*]|\*+[^*/])*\*+/|[][{}:,]|[^][{}:,"/[:space:]]+' |
    LC_ALL=C awk '
      /^\/[\/*]/ { next }
      $0 == "{" || $0 == "[" { key[++depth] = ""; next }
      $0 == "}" || $0 == "]" { depth--; next }
      $0 == "," { key[depth] = ""; next }
      $0 == ":" { key[depth] = last; next }
      { last = $0 }
      depth == 3 && key[1] == "\"references\"" && key[3] == "\"path\"" {
        gsub(/^"|"$/, ""); gsub(/\\+/, "/"); print
      }'
}

# Runs tsc on a project and on everything it references, which tsc -p skips.
# Sets $errors, and $gap to the reason if something could not be checked.
check_project() { # check_project <dir> <tsc>
  local dir="$1" tsc="$2" i config ref out code limit edges=""
  local -a configs=("$(cd "$dir" && pwd -P)/tsconfig.json") args=(-p .)
  local -A index=(["${configs[0]}"]=0)
  errors=""; gap=""
  for ((i = 0; i < ${#configs[@]}; i++)); do
    config="${configs[i]}"
    # Composite projects always write build info, so send it nowhere.
    [ "$i" -gt 0 ] && args=(--incremental --tsBuildInfoFile /dev/null -p "$config")
    limit=$((total_limit - SECONDS))
    [ "$limit" -gt "$tsc_limit" ] && limit="$tsc_limit"
    [ "$limit" -gt 0 ] || { gap="ran out of time"; break; }
    out=$(cd "$dir" && timeout "$limit" "$tsc" --noEmit --pretty false "${args[@]}" 2>&1 < /dev/null)
    code=$?
    if [ "$code" -eq 124 ]; then
      if [ "$limit" -lt "$tsc_limit" ]; then gap="ran out of time"; else gap="tsc timed out"; fi
    elif [ "$code" -ne 0 ] && LC_ALL=C awk '
      /error TS6305:/ { unbuilt = 1; next } /error TS/ { other = 1 } END { exit !unbuilt || other }' <<< "$out"; then
      # TS6305 is not a type error: tsc wants the build output of a reference.
      gap="${gap:-projects it references are not built (tsc -b)}"
    elif [ "$code" -ne 0 ]; then
      errors+="$(printf '%s\n' "$out" | head -40)"$'\n'
    fi

    while IFS= read -r ref; do
      case "$ref" in /*) ;; *) ref="$(dirname "$config")/$ref" ;; esac
      case "$ref" in *.json) ;; *) ref="$ref/tsconfig.json" ;; esac
      [ -f "$ref" ] || continue # tsc reports missing references itself
      ref="$(cd "$(dirname "$ref")" && pwd -P)/$(basename "$ref")"
      [ -n "${index[$ref]:-}" ] || { index[$ref]=${#configs[@]}; configs+=("$ref"); }
      edges+="$i ${index[$ref]}"$'\n'
    done < <(references "$config")
  done
  if [[ "$gap" == *"not built"* ]] && ! printf '%s' "$edges" | tsort > /dev/null 2>&1; then
    gap="its project references form a cycle"
  fi
}

if [ "$mode" = "mark" ]; then
  file=$(printf '%s' "$input" | sed -nE 's/.*"file_path"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)+\.(ts|tsx|mts|cts))".*/\1/p' | head -1 | sed -E 's/\\(["\\/])/\1/g')
  [ -z "$file" ] && exit 0
  case "$file" in */node_modules/*|*/_generated/*) exit 0 ;; esac
  dir=$(find_up "$(dirname "$file")" tsconfig.json) || exit 0
  # Always append: a check that is running now must see that the project changed again.
  printf '%s\n' "$dir" >> "$state.dirs"
  exit 0
fi

if [ "$mode" = "check" ]; then
  [ -s "$state.dirs" ] || exit 0
  lines=$(wc -l < "$state.dirs")
  mapfile -t dirs < <(head -n "$lines" "$state.dirs" | awk '!seen[$0]++')
  report=""; notes=""
  skipped=""; failing=""; unfinished="" # lines for the next list
  no_tsc=""
  for dir in "${dirs[@]}"; do
    [ -d "$dir" ] || continue
    if ! bin=$(find_up "$dir" node_modules/.bin/tsc); then
      grep -qxF -- "$dir" "$state.no-tsc" 2>/dev/null && continue # said before
      no_tsc+="$dir"$'\n'
      notes+="$dir was not checked: it has no node_modules/.bin/tsc. Are its dependencies installed?"$'\n'
      continue
    fi
    if [ "$SECONDS" -ge "$total_limit" ]; then
      skipped+="$dir"$'\n'
      notes+="$dir was skipped for lack of time. It goes first next time."$'\n'
      continue
    fi
    check_project "$dir" "$bin/node_modules/.bin/tsc"
    if [ -n "$errors" ]; then
      failing+="$dir"$'\n'
      report+="TypeScript errors in $dir:"$'\n'"$errors"
    elif [ -n "$gap" ]; then
      unfinished+="$dir"$'\n'
      notes+="$dir was not fully checked: $gap."$'\n'
    fi
  done

  tries=0
  if [ -n "$failing" ]; then
    tries=$(cat "$state.tries" 2>/dev/null)
    [[ "$tries" =~ ^[0-3]$ ]] || tries=0
    tries=$((tries + 1))
    if [ "$tries" -gt 3 ]; then
      tries=0; notes+="Type errors remain after 3 attempts in:"$'\n'"$failing"
    else
      # Without a working counter the turn could never end, so do not block then.
      { echo "$tries" > "$state.tries"; } 2>/dev/null
      if [ "$(cat "$state.tries" 2>/dev/null)" != "$tries" ]; then
        tries=0; notes+="Type errors were found, but not sent back to Claude because $state.tries cannot be written:"$'\n'"$failing"
      fi
    fi
  fi
  # While blocking, keep all that did not pass: the user sees no message on exit 2.
  # When the turn ends, keep only projects that never started. The first in the
  # list always starts, so that list shrinks with every turn.
  keep="$skipped"
  [ "$tries" -gt 0 ] && keep+="$failing$unfinished$no_tsc"
  # Keep the marks added while tsc was running, too.
  { printf '%s' "$keep"; tail -n +"$((lines + 1))" "$state.dirs"; } > "$state.new" && mv "$state.new" "$state.dirs"

  if [ "$tries" -gt 0 ]; then
    printf '%s\n%sFix these type errors before finishing (attempt %s/3).\n' "$report" "$notes" "$tries" >&2
    exit 2
  fi
  rm -f "$state.tries" 2>/dev/null
  [ -z "$no_tsc" ] || { printf '%s' "$no_tsc" >> "$state.no-tsc"; } 2>/dev/null
  [ -s "$state.dirs" ] || rm -f "$state.dirs"
  [ -n "$notes" ] || exit 0
  notes="${notes%$'\n'}"; notes="${notes//\\/\\\\}"; notes="${notes//\"/\\\"}"; notes="${notes//$'\n'/\\n}"
  printf '{"systemMessage":"Typecheck: %s"}\n' "${notes//[[:cntrl:]]/ }"
  exit 0
fi
