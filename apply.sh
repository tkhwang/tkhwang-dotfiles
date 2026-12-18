#!/usr/bin/env bash
# Apply this repo's configs to the current machine, one section at a time.
#   ./apply.sh                 every section, in order
#   ./apply.sh script ...      only the named sections
#   ./apply.sh --list          list sections
# A failing section is reported and the rest still run; the exit status is 1 if any failed.
set -uo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
. "$root/lib/log.sh"

# name|title|command (run from the repo root). Add a line here to integrate a section.
sections=(
  "script|script|./shell/apply.sh"
  "coding-agent/statusline|coding-agent/statusline|./coding-agent/statusline/statusline.sh apply"
  "coding-agent/mco|coding-agent/mco|./coding-agent/mco/apply.sh"
  "terminal/herdr|terminal/herdr|./terminal/herdr/apply.sh"
)

if [ "${1:-}" = "--list" ]; then
  for s in "${sections[@]}"; do IFS='|' read -r name title cmd <<<"$s"; printf '%-26s %s\n' "$name" "$cmd"; done
  exit 0
fi

wanted=("$@")
for w in "${wanted[@]+"${wanted[@]}"}"; do
  found=0
  for s in "${sections[@]}"; do [ "${s%%|*}" = "$w" ] && found=1; done
  if [ $found = 0 ]; then log_fail "unknown section: $w (see ./apply.sh --list)"; exit 2; fi
done

ok=() failed=()
for s in "${sections[@]}"; do
  IFS='|' read -r name title cmd <<<"$s"
  if [ ${#wanted[@]} -gt 0 ] && [[ " ${wanted[*]} " != *" $name "* ]]; then continue; fi
  log_section "$title"
  if (cd "$root" && eval "$cmd"); then ok+=("$name"); else failed+=("$name"); log_fail "$name failed"; fi
done

log_section "summary"
[ ${#ok[@]} -gt 0 ] && log_ok "applied: ${ok[*]}"
if [ ${#failed[@]} -gt 0 ]; then log_fail "failed: ${failed[*]}"; exit 1; fi
