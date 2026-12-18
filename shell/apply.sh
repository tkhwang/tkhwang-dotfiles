#!/usr/bin/env bash
# Link this repo's shell functions into ~/.tkhwang-shell.zsh and source it from ~/.zshrc.
# Also removes a cd function written inline in ~/.zshrc (old README install), so the repo file wins.
# Safe to re-run: backs up a real file once, no-ops if the link and source line already exist.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../lib/log.sh"

repo_file="$here/shell.zsh"
target="$HOME/.tkhwang-shell.zsh"
zshrc="$HOME/.zshrc"
stamp="$(date +%Y%m%d-%H%M%S)"

if [ -L "$target" ] && [ "$(readlink "$target")" = "$repo_file" ]; then
  log_info "already linked: ~/.tkhwang-shell.zsh -> $repo_file"
else
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    mv "$target" "$target.bak-$stamp"
    log_info "backed up existing file to $target.bak-$stamp"
  fi
  ln -sfn "$repo_file" "$target"
  log_ok "linked ~/.tkhwang-shell.zsh -> $repo_file"
fi

touch "$zshrc"

# Drop the inline cd function (one-line or multi-line form) and the comment lines right above it.
# The block must end on a "}" line at column 0 within 30 lines; otherwise ~/.zshrc is left untouched.
start_line="$(grep -nE '^function cd[[:space:]]*\{' "$zshrc" | head -1 | cut -d: -f1 || true)"
if [ -n "$start_line" ]; then
  end_line="$(awk -v s="$start_line" '
    NR == s { if ($0 ~ /\}[[:space:]]*(#.*)?$/) { print NR; exit } next }
    NR > s && /^\}[[:space:]]*(#.*)?$/ { print NR; exit }
    NR > s + 30 { exit }
  ' "$zshrc")"
  if [ -z "$end_line" ]; then
    log_fail "inline cd function at ~/.zshrc:$start_line has no closing \"}\" at column 0; remove it by hand"
    exit 1
  fi
  first_line="$start_line"
  while [ "$first_line" -gt 1 ] && sed -n "$((first_line - 1))p" "$zshrc" | grep -qE '^# Display the current path( after changing the directory \(cd\)\.)?$'; do
    first_line=$((first_line - 1))
  done
  cp "$zshrc" "$zshrc.bak-$stamp"
  tmp="$(mktemp)"
  sed "${first_line},${end_line}d" "$zshrc" > "$tmp"
  cat "$tmp" > "$zshrc"
  rm -f "$tmp"
  log_ok "removed inline cd function from ~/.zshrc:$first_line-$end_line (backup: $zshrc.bak-$stamp)"
fi

line='[ -f ~/.tkhwang-shell.zsh ] && source ~/.tkhwang-shell.zsh'
if grep -qF "$line" "$zshrc"; then
  log_info "source line already in ~/.zshrc"
else
  # Keep the directive on its own line when the file does not end with a newline.
  if [ -s "$zshrc" ] && [ -n "$(tail -c 1 "$zshrc")" ]; then echo >> "$zshrc"; fi
  echo "$line" >> "$zshrc"
  log_ok "added source line to ~/.zshrc"
fi

log_info "run: source ~/.zshrc"
