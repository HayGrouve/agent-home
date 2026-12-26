#!/usr/bin/env bash
# Typecheck TypeScript projects Claude edited, before it finishes a turn.
#   typecheck.sh mark  -> PostToolUse(Write|Edit): remember the tsconfig dir of each edited .ts/.tsx file
#   typecheck.sh check -> Stop: run `tsc --noEmit` in remembered dirs; on errors exit 2 so Claude fixes them
# A project is remembered until it passes. After 3 failed attempts it stops blocking,
# and the user is told when the turn ends. No jq dependency.

mode="$1"
input=$(cat)
session=$(printf '%s' "$input" | sed -nE 's/.*"session_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)
state="${TMPDIR:-/tmp}/claude-typecheck-${session:-default}.dirs" # lines of <dir>[<tab><failed attempts>]
max_tries=3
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

# Prints the "references" paths of a tsconfig (JSON with comments). With
# "solution", only if the config has no files of its own ("files": []).
references() { # references <config> [solution]
  tr '\n' '\r' < "$1" |
    LC_ALL=C grep -aoE '"([^"\\]|\\.)*"|//[^'$'\r'']*|/\*([^*]|\*+[^*/])*\*+/|[][{}:,]|[^][{}:,"/[:space:]]+' |
    LC_ALL=C awk -v solution="${2:-}" '
      /^\/[\/*]/ { next }
      $0 == "{" || $0 == "[" { key[++depth] = ""; next }
      $0 == "}" || $0 == "]" { depth--; next }
      $0 == "," { key[depth] = ""; next }
      $0 == ":" { key[depth] = last; if (depth == 1 && last == "\"files\"") files = 1; next }
      { last = $0 }
      depth == 2 && (key[1] == "\"files\"" || key[1] == "\"include\"") { listed = 1 }
      depth == 3 && key[1] == "\"references\"" && key[3] == "\"path\"" {
        gsub(/^"|"$/, ""); gsub(/\\+/, "/"); refs = refs $0 "\n"
      }
      END { if (!solution || (files && !listed)) printf "%s", refs }'
}

# Runs tsc on a project, and on everything it references if it is a solution.
# Sets $errors and $result: pass, fail, unbuilt, slow, or skipped (ran out of
# time only because other projects went first).
check_project() { # check_project <dir> <tsc> <is_first>
  local dir="$1" tsc="$2" first="$3" i config ref out code limit unbuilt="" slow="" skipped=""
  local -a configs=("$dir/tsconfig.json") args=(-p .)
  local -A seen=(["$(cd "$dir" && pwd -P)/tsconfig.json"]=1)
  errors=""
  for ((i = 0; i < ${#configs[@]}; i++)); do
    config="${configs[i]}"
    # Composite projects always write build info, so send it nowhere.
    [ "$i" -gt 0 ] && args=(--incremental --tsBuildInfoFile /dev/null -p "$config")
    limit=$((total_limit - SECONDS))
    [ "$limit" -gt "$tsc_limit" ] && limit="$tsc_limit"
    code=124
    if [ "$limit" -gt 0 ]; then
      out=$(cd "$dir" && timeout "$limit" "$tsc" --noEmit --pretty false "${args[@]}" 2>&1 < /dev/null)
      code=$?
    fi
    if [ "$code" -eq 124 ]; then
      if [ "$first" = 1 ] || [ "$limit" -eq "$tsc_limit" ]; then slow=1; else skipped=1; fi
    elif [ "$code" -ne 0 ]; then
      # TS6305: a referenced project has no build output yet. Not a type error.
      if [ "$i" -gt 0 ] && [[ "$out" == *"error TS6305:"* ]] &&
        ! printf '%s\n' "$out" | grep -v 'error TS6305:' | grep -q 'error TS'; then
        unbuilt=1
      else
        errors+="$(printf '%s\n' "$out" | head -40)"$'\n'
      fi
    fi

    while IFS= read -r ref; do
      case "$ref" in /*) ;; *) ref="$(dirname "$config")/$ref" ;; esac
      case "$ref" in *.json) ;; *) ref="$ref/tsconfig.json" ;; esac
      [ -f "$ref" ] || continue # tsc reports missing references itself
      ref="$(cd "$(dirname "$ref")" && pwd -P)/$(basename "$ref")"
      [ -n "${seen[$ref]:-}" ] && continue
      seen[$ref]=1
      configs+=("$ref")
    done < <(if [ "$i" -eq 0 ]; then references "$config" solution; else references "$config"; fi)
  done

  if [ -n "$errors" ]; then result=fail
  elif [ -n "$slow" ]; then result=slow
  elif [ -n "$skipped" ]; then result=skipped
  elif [ -n "$unbuilt" ]; then result=unbuilt
  else result=pass; fi
}

json_string() { # json_string <text> -> prints it as a JSON string
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  printf '"%s"' "${s//[[:cntrl:]]/ }"
}

if [ "$mode" = "mark" ]; then
  file=$(printf '%s' "$input" | sed -nE 's/.*"file_path"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)+\.(ts|tsx|mts|cts))".*/\1/p' | head -1 | sed -E 's/\\(["\\/])/\1/g')
  [ -z "$file" ] && exit 0
  case "$file" in */node_modules/*|*/_generated/*) exit 0 ;; esac
  dir=$(find_up "$(dirname "$file")" tsconfig.json) || exit 0
  # Always append: a check that is running now must see that the project changed again.
  printf '%s\n' "$dir" >> "$state"
  exit 0
fi

if [ "$mode" = "check" ]; then
  [ -s "$state" ] || exit 0
  declare -A tries=()
  dirs=()
  lines=0
  while IFS=$'\t' read -r dir count; do
    lines=$((lines + 1))
    [ -n "$dir" ] && [ -z "${tries[$dir]:-}" ] || continue
    dirs+=("$dir")
    tries[$dir]="${count:-0}"
  done < "$state"

  report=""; notes=""; first=1
  skipped=""; failing=""; unfinished=""; given_up="" # state lines to keep
  for dir in "${dirs[@]}"; do
    [ -d "$dir" ] || continue
    bin=$(find_up "$dir" node_modules/.bin/tsc) || continue
    check_project "$dir" "$bin/node_modules/.bin/tsc" "$first"
    first=0
    n="${tries[$dir]}"
    [ "$result" = fail ] && n=$((n + 1))
    line="$dir"$'\t'"$n"$'\n'
    case "$result" in
      fail)
        if [ "$n" -le "$max_tries" ]; then
          failing+="$line"
          report+="TypeScript errors in $dir (attempt $n/$max_tries):"$'\n'"$errors"
        else
          given_up+="$line"
          notes+="$dir still has type errors after $max_tries attempts."$'\n'
        fi ;;
      slow)
        unfinished+="$line"
        notes+="$dir was not fully checked: tsc timed out."$'\n' ;;
      unbuilt)
        unfinished+="$line"
        notes+="$dir was not fully checked: projects it references are not built (tsc -b)."$'\n' ;;
      skipped)
        skipped+="$line"
        notes+="$dir was skipped for lack of time. It goes first next time."$'\n' ;;
    esac
  done

  # Claude Code shows the user nothing on exit 2, so while blocking, keep every
  # project that did not pass and report it again when the turn ends. Then
  # forget the ones that would only fail or time out again on every later turn.
  if [ -n "$failing" ]; then
    keep="$skipped$failing$unfinished$given_up"
  else
    keep="$skipped$(printf '%s' "$unfinished" | grep -v $'\t0$')"
    [ -n "$keep" ] && keep="${keep%$'\n'}"$'\n'
  fi
  # Keep the marks added while tsc was running, too.
  { printf '%s' "$keep"; tail -n +"$((lines + 1))" "$state"; } > "$state.new" && mv "$state.new" "$state"
  [ -s "$state" ] || rm -f "$state"

  if [ -n "$failing" ]; then
    printf '%s\n%sFix these type errors before finishing.\n' "$report" "$notes" >&2
    exit 2
  fi
  [ -n "$notes" ] && printf '{"systemMessage":%s}\n' "$(json_string "Typecheck: ${notes%$'\n'}")"
  exit 0
fi
