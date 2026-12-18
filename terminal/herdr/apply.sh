#!/usr/bin/env bash
# Link this repo's herdr config into ~/.config/herdr and reload the server.
# Safe to re-run: backs up a real file once, no-ops if the link already exists.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../../lib/log.sh"

repo_config="$here/config.toml"
target="$HOME/.config/herdr/config.toml"

mkdir -p "$HOME/.config/herdr"

if [ -L "$target" ] && [ "$(readlink "$target")" = "$repo_config" ]; then
  log_info "already linked: ~/.config/herdr/config.toml -> $repo_config"
else
  if [ -L "$target" ]; then
    log_info "replacing link: ~/.config/herdr/config.toml -> $(readlink "$target")"
  elif [ -e "$target" ]; then
    backup="$target.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$target" "$backup"
    log_info "backed up existing config to $backup"
  fi
  ln -sfn "$repo_config" "$target"
  log_ok "linked ~/.config/herdr/config.toml -> $repo_config"
fi

if ! command -v herdr >/dev/null 2>&1; then
  log_info "herdr not installed; skipped config check and reload"
  exit 0
fi

if herdr config check; then
  log_ok "herdr config check passed"
else
  log_fail "herdr config check failed; fix before reloading"
  exit 1
fi

if herdr server reload-config; then
  log_ok "herdr config reloaded"
else
  log_info "herdr server not running; config applies on next start"
fi
