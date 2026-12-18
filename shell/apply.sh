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

# Drop the inline cd function and its comments from ~/.zshrc (one-line or multi-line form).
if grep -qE '^function cd[[:space:]]*\{' "$zshrc"; then
  cp "$zshrc" "$zshrc.bak-$stamp"
  tmp="$(mktemp)"
  awk '
    /^# Display the current path( after changing the directory \(cd\)\.)?$/ { next }
    !in_cd && /^function cd[[:space:]]*\{/ {
      if ($0 !~ /\}[[:space:]]*$/) in_cd = 1
      next
    }
    in_cd { if ($0 ~ /^\}[[:space:]]*$/) in_cd = 0; next }
    { print }
  ' "$zshrc" > "$tmp"
  cat "$tmp" > "$zshrc"
  rm -f "$tmp"
  log_ok "removed inline cd function from ~/.zshrc (backup: $zshrc.bak-$stamp)"
fi

line='[ -f ~/.tkhwang-shell.zsh ] && source ~/.tkhwang-shell.zsh'
if grep -qF "$line" "$zshrc"; then
  log_info "source line already in ~/.zshrc"
else
  echo "$line" >> "$zshrc"
  log_ok "added source line to ~/.zshrc"
fi

log_info "run: source ~/.zshrc"
