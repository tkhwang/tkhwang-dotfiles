# Shared output helpers for apply scripts. Source it; do not run it.
#   [*] information   [+] positive (changed / succeeded)   [-] negative (failed / skipped)
# Section titles are [*] lines too, told apart by a blank line before, bold text and a trailing rule.
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  _c_info=$'\033[36m' _c_ok=$'\033[32m' _c_fail=$'\033[31m' _c_head=$'\033[1m' _c_off=$'\033[0m'
else
  _c_info='' _c_ok='' _c_fail='' _c_head='' _c_off=''
fi

log_info() { printf '%s[*]%s %s\n' "$_c_info" "$_c_off" "$*"; }
log_ok()   { printf '%s[+]%s %s\n' "$_c_ok" "$_c_off" "$*"; }
log_fail() { printf '%s[-]%s %s\n' "$_c_fail" "$_c_off" "$*" >&2; }

# "[*] title ────────" padded to a fixed width; a blank line separates it from the previous section.
log_section() {
  local title="$*" n rule
  n=$((44 - ${#title})); [ "$n" -lt 4 ] && n=4
  rule="$(printf '%*s' "$n" '' | sed 's/ /─/g')"
  [ -n "${_log_section_seen:-}" ] && echo
  _log_section_seen=1
  printf '%s%s[*] %s %s%s\n' "$_c_head" "$_c_info" "$title" "$rule" "$_c_off"
}
