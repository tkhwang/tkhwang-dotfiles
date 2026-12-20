#!/usr/bin/env bash
# Back up / apply coding agents' status line settings to / from this repo.
#
#   statusline.sh backup [claude|codex|grok ...]   # ~ -> repo
#   statusline.sh apply  [claude|codex|grok ...]   # repo -> ~ (changed files saved as .bak-<timestamp>)
#   statusline.sh diff   [claude|codex|grok ...]   # show repo vs ~ differences
#
# No agent name = every agent. Only the status line part of each config file
# is stored and replaced; the rest of the config file is left as it is.
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")" && pwd)"
. "$repo_dir/../../lib/log.sh"
agents="claude codex grok"
stamp="$(date +%Y%m%d-%H%M%S)"

# Sets, per agent:
#   kind   json | toml
#   conf   live config file
#   frag   repo file holding the status line part of conf
#   sel    json: jq path   toml: table name
#   keys   toml: ERE of the keys in that table that belong to the status line
#   files  "repo name:live path" pairs of scripts copied as whole files
load_spec() {
  files=""
  keys=""
  case "$1" in
    claude)
      kind=json
      conf="$HOME/.claude/settings.json"
      frag=statusline.json
      sel=statusLine
      files="statusline-command.sh:$HOME/.claude/statusline-command.sh statusline-repo-first.sh:$HOME/.claude/statusline-repo-first.sh"
      ;;
    codex)
      kind=toml
      conf="$HOME/.codex/config.toml"
      frag=statusline.toml
      sel=tui
      keys='status_line(_use_colors|_provider)?'
      ;;
    grok)
      kind=toml
      conf="$HOME/.grok/config.toml"
      frag=statusline.toml
      sel=ui.status_line
      keys='[A-Za-z0-9_-]+'
      files="statusline.sh:$HOME/.grok/statusline.sh"
      ;;
    *) return 1 ;;
  esac
  frag="$repo_dir/$1/$frag"
}

usage() {
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

rel() {
  case "$1" in
    "$repo_dir"/*) echo "${1#"$repo_dir"/}" ;;
    *) echo "$sel" ;;
  esac
}

# --- TOML: one table's matching keys, by line (multi-line values followed) ---
# Shared awk prelude: tracks the current table and multi-line values.
# scan() walks a value the way TOML reads it, so brackets inside strings
# ("...", '...', """...""", '''...''') and after a # comment are not counted.
# `depth` (open arrays/inline tables) and `mode` (inside a multi-line string)
# carry across lines; a value continues while either is non-zero.
toml_awk_lib='
BEGIN { q = "\047"; qqq = q q q; dq = "\""; dqqq = dq dq dq }
function is_header(l) { return l ~ /^[ \t]*\[[^=,]*\][ \t]*(#.*)?$/ }
function header_name(l,   h) {
  h = l; sub(/^[ \t]*\[+/, "", h); sub(/\]+[ \t]*(#.*)?$/, "", h); gsub(/[ \t]/, "", h); return h
}
function is_any_key(l) { return l ~ /^[ \t]*[A-Za-z0-9_.\"\047-]+[ \t]*=/ }
function is_key(l) { return l ~ ("^[ \t]*(" K ")[ \t]*=") }
function in_value() { return depth > 0 || mode > 0 }
function start_value(l,   v) { depth = 0; mode = 0; v = l; sub(/^[^=]*=/, "", v); scan(v) }
function scan(l,   i, n, c) {
  n = length(l); i = 1
  while (i <= n) {
    c = substr(l, i, 1)
    if (mode == 1) {
      if (c == "\\") { i += 2; continue }
      if (substr(l, i, 3) == dqqq) { mode = 0; i += 3; continue }
      i++; continue
    }
    if (mode == 2) {
      if (substr(l, i, 3) == qqq) { mode = 0; i += 3; continue }
      i++; continue
    }
    if (c == "#") return
    if (substr(l, i, 3) == dqqq) { mode = 1; i += 3; continue }
    if (substr(l, i, 3) == qqq) { mode = 2; i += 3; continue }
    if (c == dq) {
      for (i++; i <= n; i++) { c = substr(l, i, 1); if (c == "\\") { i++; continue } if (c == dq) break }
      i++; continue
    }
    if (c == q) {
      for (i++; i <= n && substr(l, i, 1) != q; i++) ;
      i++; continue
    }
    if (c == "[" || c == "{") depth++
    else if (c == "]" || c == "}") depth--
    i++
  }
}
'

# Print "[table]" and the matching key lines of conf.
toml_extract() {
  local conf="$1" table="$2" keys="$3"
  echo "[$table]"
  awk -v T="$table" -v K="$keys" "$toml_awk_lib"'
    in_value() { if (keep) print; scan($0); next }
    is_header($0) { intable = ($0 !~ /^[ \t]*\[\[/ && header_name($0) == T); next }
    is_any_key($0) { keep = intable && is_key($0); if (keep) print; start_value($0) }
  ' "$conf"
}

# Write conf with the table's matching keys replaced by the fragment's keys.
toml_merge() {
  local conf="$1" table="$2" keys="$3" fragment="$4"
  awk -v T="$table" -v K="$keys" -v FR="$fragment" "$toml_awk_lib"'
    BEGIN {
      while ((getline l < FR) > 0) if (!is_header(l) && l !~ /^[ \t]*$/) body = body l "\n"
      close(FR)
    }
    in_value() { if (!drop) print; scan($0); next }
    is_header($0) {
      intable = ($0 !~ /^[ \t]*\[\[/ && header_name($0) == T)
      print
      if (intable && !done) { printf "%s", body; done = 1 }
      next
    }
    is_any_key($0) { drop = intable && is_key($0); if (!drop) print; start_value($0); next }
    { print }
    END { if (!done) printf "\n[%s]\n%s", T, body }
  ' "$conf"
}

# Print the live status line part of conf in the repo fragment's format.
live_fragment() {
  case "$kind" in
    json) jq -S ".$sel // empty" "$conf" ;;
    toml) toml_extract "$conf" "$sel" "$keys" ;;
  esac
}

has_live_fragment() {
  [ -f "$conf" ] || return 1
  case "$kind" in
    json) [ -n "$(jq ".$sel // empty" "$conf")" ] ;;
    toml) [ "$(toml_extract "$conf" "$sel" "$keys" | wc -l)" -gt 1 ] ;;
  esac
}

save_bak() {
  local bak="$1.bak-$stamp"
  # Both Codex tables can change in a single apply. Keep the original backup.
  if [ -f "$bak" ]; then return 0; fi
  cp -p "$1" "$bak"
  log_info "saved $bak"
}

# --- commands -----------------------------------------------------------------
backup_one() {
  local name="$1" tmp pair repo_file live
  if has_live_fragment; then
    tmp="$(mktemp)"
    live_fragment >"$tmp"
    mkdir -p "$(dirname "$frag")"
    if [ -f "$frag" ] && cmp -s "$tmp" "$frag"; then
      log_info "$name: $(rel "$frag") unchanged"
      rm -f "$tmp"
    else
      mv "$tmp" "$frag"; chmod 644 "$frag"
      log_ok "$name: $(rel "$frag") <- $conf"
    fi
  else
    log_fail "$name: skip: no status line in $conf"
  fi
  for pair in $files; do
    repo_file="$repo_dir/$name/${pair%%:*}"
    live="${pair#*:}"
    if [ ! -f "$live" ]; then
      log_fail "$name: skip: $live not found"
    elif [ -f "$repo_file" ] && cmp -s "$live" "$repo_file"; then
      log_info "$name: $(rel "$repo_file") unchanged"
    else
      cp "$live" "$repo_file"
      log_ok "$name: $(rel "$repo_file") <- $live"
    fi
  done
}

apply_one() {
  local name="$1" tmp pair repo_file live
  if [ ! -f "$frag" ]; then
    log_fail "$name: skip: $(rel "$frag") not in repo"
  elif has_live_fragment && cmp -s <(live_fragment) "$frag"; then
    log_info "$name: $conf unchanged"
  else
    mkdir -p "$(dirname "$conf")"
    local base="$conf"
    if [ ! -f "$conf" ]; then
      base="$(mktemp)"
      [ "$kind" = json ] && echo '{}' >"$base"
    fi
    tmp="$(mktemp)"
    case "$kind" in
      json) jq --slurpfile f "$frag" ".$sel = \$f[0]" "$base" >"$tmp" ;;
      toml) toml_merge "$base" "$sel" "$keys" "$frag" >"$tmp" ;;
    esac
    if [ "$base" != "$conf" ]; then rm -f "$base"; else save_bak "$conf"; fi
    cat "$tmp" >"$conf"
    rm -f "$tmp"
    log_ok "$name: $conf <- $(rel "$frag")"
  fi
  for pair in $files; do
    repo_file="$repo_dir/$name/${pair%%:*}"
    live="${pair#*:}"
    if [ ! -f "$repo_file" ]; then
      log_fail "$name: skip: $(rel "$repo_file") not in repo"
    elif [ -f "$live" ] && cmp -s "$repo_file" "$live"; then
      log_info "$name: $live unchanged"
    else
      mkdir -p "$(dirname "$live")"
      if [ -f "$live" ]; then save_bak "$live"; fi
      cp "$repo_file" "$live"
      chmod +x "$live"
      log_ok "$name: $live <- $(rel "$repo_file")"
    fi
  done
}

diff_pair() {
  local name="$1" label="$2" a="$3" b="$4"
  [ -f "$a" ] || a=/dev/null
  [ -f "$b" ] || b=/dev/null
  if cmp -s "$a" "$b"; then
    log_info "$name: $label in sync"
  else
    log_info "$name: $label differs (--- repo, +++ live)"
    diff -u "$a" "$b" || true
  fi
}

diff_one() {
  local name="$1" tmp pair
  tmp="$(mktemp)"
  if has_live_fragment; then live_fragment >"$tmp"; else rm -f "$tmp"; fi
  diff_pair "$name" "$(rel "$frag")" "$frag" "$tmp"
  rm -f "$tmp"
  for pair in $files; do
    diff_pair "$name" "${pair%%:*}" "$repo_dir/$name/${pair%%:*}" "${pair#*:}"
  done
}

[ $# -ge 1 ] || usage 1
cmd="$1"
shift
case "$cmd" in
  backup | apply | diff) ;;
  -h | --help | help) usage 0 ;;
  *)
    log_fail "unknown command: $cmd"
    usage 1
    ;;
esac
command -v jq >/dev/null || { log_fail "jq is required"; exit 1; }

selected="${*:-$agents}"
for name in $selected; do
  load_spec "$name" || { log_fail "unknown agent: $name (choose from: $agents)"; exit 1; }
done
for name in $selected; do
  load_spec "$name"
  "${cmd}_one" "$name"

  # Generate only the bundled server's launch settings for this checkout.
  if [ "$name" = codex ] && [ "$cmd" != backup ] && [ -f "$frag" ] &&
     grep -Eq '^[[:space:]]*status_line_provider[[:space:]]*=.*"tkhwang-statusline"' "$frag"; then
    sel=mcp_servers.tkhwang-statusline
    keys='command|args'
    frag="$(mktemp)"
    {
      echo "[$sel]"
      echo 'command = "python3"'
      printf 'args = ["-u", %s]\n' "$(jq -Rn --arg path "$repo_dir/codex/statusline.py" '$path')"
    } >"$frag"
    "${cmd}_one" "$name-provider"
    rm -f "$frag"
  fi
done
