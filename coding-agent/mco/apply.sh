#!/usr/bin/env bash
# Link this repo's mco workflow helpers into ~/.mco-workflow.zsh and source it from ~/.zshrc.
# Safe to re-run: backs up a real file once, no-ops if the link already exists.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../../lib/log.sh"

repo_file="$here/mco-workflow.zsh"
target="$HOME/.mco-workflow.zsh"

if [ -L "$target" ] && [ "$(readlink "$target")" = "$repo_file" ]; then
  log_info "already linked: ~/.mco-workflow.zsh -> $repo_file"
else
  if [ -L "$target" ]; then
    log_info "replacing link: ~/.mco-workflow.zsh -> $(readlink "$target")"
  elif [ -e "$target" ]; then
    backup="$target.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$target" "$backup"
    log_info "backed up existing file to $backup"
  fi
  ln -sfn "$repo_file" "$target"
  log_ok "linked ~/.mco-workflow.zsh -> $repo_file"
fi

line='[ -f ~/.mco-workflow.zsh ] && source ~/.mco-workflow.zsh'
if grep -qF "$line" "$HOME/.zshrc" 2>/dev/null; then
  log_info "source line already in ~/.zshrc"
else
  # Keep the directive on its own line when the file does not end with a newline.
  if [ -s "$HOME/.zshrc" ] && [ -n "$(tail -c 1 "$HOME/.zshrc")" ]; then echo >> "$HOME/.zshrc"; fi
  echo "$line" >> "$HOME/.zshrc"
  log_ok "added source line to ~/.zshrc"
fi

log_info "run: source ~/.zshrc"
