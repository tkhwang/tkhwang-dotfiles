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
      files="statusline-command.sh:$HOME/.claude/statusline-command.sh"
      ;;
    codex)
      kind=toml
      conf="$HOME/.codex/config.toml"
      frag=statusline.toml
      sel=tui
      keys='status_line[A-Za-z0-9_]*'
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

rel() { echo "${1#"$repo_dir"/}"; }

# --- TOML: one table's matching keys, by line (multi-line arrays followed) ---
# Shared awk prelude: tracks the current table and multi-line values.
toml_awk_lib='
function is_header(l) { return l ~ /^[ \t]*\[[^=,]*\][ \t]*(#.*)?$/ }
function header_name(l,   h) {
  h = l; sub(/^[ \t]*\[+/, "", h); sub(/\]+[ \t]*(#.*)?$/, "", h); gsub(/[ \t]/, "", h); return h
}
function depth_of(l,   o, c) { o = gsub(/\[/, "[", l); c = gsub(/\]/, "]", l); return o - c }
function is_key(l) { return l ~ ("^[ \t]*(" K ")[ \t]*=") }
'

# Print "[table]" and the matching key lines of conf.
toml_extract() {
  local conf="$1" table="$2" keys="$3"
  echo "[$table]"
  awk -v T="$table" -v K="$keys" "$toml_awk_lib"'
    depth > 0 { print; depth += depth_of($0); next }
    is_header($0) { intable = ($0 !~ /^[ \t]*\[\[/ && header_name($0) == T); next }
    intable && is_key($0) { print; v = $0; sub(/^[^=]*=/, "", v); depth = depth_of(v) }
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
    depth > 0 { if (!drop) print; depth += depth_of($0); next }
    is_header($0) {
      intable = ($0 !~ /^[ \t]*\[\[/ && header_name($0) == T)
      print
      if (intable && !done) { printf "%s", body; done = 1 }
      next
    }
    intable && is_key($0) { drop = 1; v = $0; sub(/^[^=]*=/, "", v); depth = depth_of(v); next }
    { drop = 0; print }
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
  cp -p "$1" "$bak"
  echo "  saved $bak"
}

# --- commands -----------------------------------------------------------------
backup_one() {
  local name="$1" tmp pair repo_file live
  if has_live_fragment; then
    tmp="$(mktemp)"
    live_fragment >"$tmp"
    mkdir -p "$(dirname "$frag")"
    if [ -f "$frag" ] && cmp -s "$tmp" "$frag"; then
      echo "[$name] $(rel "$frag") unchanged"
      rm -f "$tmp"
    else
      mv "$tmp" "$frag"; chmod 644 "$frag"
      echo "[$name] $(rel "$frag") <- $conf"
    fi
  else
    echo "[$name] skip: no status line in $conf"
  fi
  for pair in $files; do
    repo_file="$repo_dir/$name/${pair%%:*}"
    live="${pair#*:}"
    if [ ! -f "$live" ]; then
      echo "[$name] skip: $live not found"
    elif [ -f "$repo_file" ] && cmp -s "$live" "$repo_file"; then
      echo "[$name] $(rel "$repo_file") unchanged"
    else
      cp "$live" "$repo_file"
      echo "[$name] $(rel "$repo_file") <- $live"
    fi
  done
}

apply_one() {
  local name="$1" tmp pair repo_file live
  if [ ! -f "$frag" ]; then
    echo "[$name] skip: $(rel "$frag") not in repo"
  elif has_live_fragment && cmp -s <(live_fragment) "$frag"; then
    echo "[$name] $conf unchanged"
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
    echo "[$name] $conf <- $(rel "$frag")"
  fi
  for pair in $files; do
    repo_file="$repo_dir/$name/${pair%%:*}"
    live="${pair#*:}"
    if [ ! -f "$repo_file" ]; then
      echo "[$name] skip: $(rel "$repo_file") not in repo"
    elif [ -f "$live" ] && cmp -s "$repo_file" "$live"; then
      echo "[$name] $live unchanged"
    else
      mkdir -p "$(dirname "$live")"
      if [ -f "$live" ]; then save_bak "$live"; fi
      cp "$repo_file" "$live"
      chmod +x "$live"
      echo "[$name] $live <- $(rel "$repo_file")"
    fi
  done
}

diff_pair() {
  local name="$1" label="$2" a="$3" b="$4"
  [ -f "$a" ] || a=/dev/null
  [ -f "$b" ] || b=/dev/null
  if cmp -s "$a" "$b"; then
    echo "[$name] $label in sync"
  else
    echo "[$name] $label differs (--- repo, +++ live)"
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
    echo "unknown command: $cmd" >&2
    usage 1
    ;;
esac
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }

selected="${*:-$agents}"
for name in $selected; do
  load_spec "$name" || { echo "unknown agent: $name (choose from: $agents)" >&2; exit 1; }
done
for name in $selected; do
  load_spec "$name"
  "${cmd}_one" "$name"
done
