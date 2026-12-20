#!/bin/bash
# Claude Code status line: repo | branch | model | effort | ctx | 5h | 7d
input=$(cat)

# One jq call; tab-separated, empty fields replaced by "-" placeholder.
IFS=$'\t' read -r model effort ctx five five_r week week_r dir <<<"$(
  echo "$input" | jq -r '
    def pc: if . == null then "-" else (round | tostring) end;
    def s: if . == null or . == "" then "-" else tostring end;
    [ (.model.display_name | s),
      (.effort.level | s),
      (.context_window.used_percentage | pc),
      (.rate_limits.five_hour.used_percentage | pc),
      (.rate_limits.five_hour.resets_at | s),
      (.rate_limits.seven_day.used_percentage | pc),
      (.rate_limits.seven_day.resets_at | s),
      ((.workspace.current_dir // .cwd) | s)
    ] | join("\t")' 2>/dev/null
)"
for v in model effort ctx five five_r week week_r dir; do
  [ "${!v}" = "-" ] && printf -v "$v" '%s' ''
done

D=$'\e[2m'; R=$'\e[0m'
C_MODEL=$'\e[36m'; C_EFF=$'\e[35m'; C_DIR=$'\e[34m'; C_GIT=$'\e[32m'
C_OK=$'\e[32m'; C_WARN=$'\e[33m'; C_BAD=$'\e[31m'
SEP="${D} │ ${R}"

pct_color() {
  case "$1" in ''|*[!0-9]*) return ;; esac
  if [ "$1" -ge 80 ]; then printf '%s' "$C_BAD"
  elif [ "$1" -ge 50 ]; then printf '%s' "$C_WARN"
  else printf '%s' "$C_OK"; fi
}

fmt_reset() { # $1 = epoch seconds
  local left d h m
  case "$1" in ''|*[!0-9]*) return ;; esac
  left=$(( $1 - $(date +%s) ))
  [ "$left" -le 0 ] && return
  d=$((left / 86400)); h=$(( (left % 86400) / 3600 )); m=$(( (left % 3600) / 60 ))
  if [ "$d" -gt 0 ]; then printf '%dd%dh' "$d" "$h"
  elif [ "$h" -gt 0 ]; then printf '%dh%02dm' "$h" "$m"
  else printf '%dm' "$m"; fi
}

segs=()
if [ -n "$dir" ]; then
  root=$(git -C "$dir" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)
  name="${root:-$dir}"
  segs+=("${C_DIR}${name##*/}${R}")
  branch=$(git -C "$dir" --no-optional-locks symbolic-ref --short -q HEAD 2>/dev/null \
    || git -C "$dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  [ -n "$branch" ] && segs+=("${C_GIT}${branch}${R}")
fi
[ -n "$model" ]  && segs+=("${C_MODEL}${model}${R}")
[ -n "$effort" ] && segs+=("${C_EFF}${effort}${R}")
[ -n "$ctx" ]    && segs+=("ctx $(pct_color "$ctx")${ctx}%${R}")

if [ -n "$five" ]; then
  s="5h $(pct_color "$five")${five}%${R}"
  if [ -n "$five_r" ]; then r=$(fmt_reset "$five_r"); [ -n "$r" ] && s="$s${D} (${r})${R}"; fi
  segs+=("$s")
fi
if [ -n "$week" ]; then
  s="7d $(pct_color "$week")${week}%${R}"
  if [ -n "$week_r" ]; then r=$(fmt_reset "$week_r"); [ -n "$r" ] && s="$s${D} (${r})${R}"; fi
  segs+=("$s")
fi

out=""
for s in "${segs[@]}"; do
  [ -z "$out" ] && out="$s" || out="$out$SEP$s"
done
printf '%s\n' "$out"
