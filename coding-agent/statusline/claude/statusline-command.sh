#!/bin/bash
# Claude Code statusLine, mirrored from the user's Starship prompt.
#
# No custom ~/.config/starship.toml (or $STARSHIP_CONFIG) was found, so this
# reproduces Starship's *default* preset for the modules that are meaningful
# outside an interactive shell prompt, in Starship's default order/colors:
#   directory   -> bold cyan, truncation_length=3, truncate_to_repo=true
#   git_branch  -> "on " + branch icon, bold purple
#   git_status  -> bold red, [=  up_to_date  ⇡N ⇣N ? $ ! +]
# Shell-prompt-only modules (character "❯", line_break, cmd_duration, etc.)
# are intentionally left out.

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd')
model=$(printf '%s' "$input" | jq -r '.model.display_name // empty')
effort=$(printf '%s' "$input" | jq -r '.effort.level // empty')
week_pct=$(printf '%s' "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
ctx_pct=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // empty')
ctx_tokens=$(printf '%s' "$input" | jq -r '.context_window.total_input_tokens // empty')
ctx_size=$(printf '%s' "$input" | jq -r '.context_window.context_window_size // empty')
home="$HOME"

# --- ~ substitution -------------------------------------------------------
dir="$cwd"
case "$dir" in
  "$home") dir="~" ;;
  "$home"/*) dir="~${dir#$home}" ;;
esac

# --- git repo root (skip optional locks: read-only status queries) --------
git_root=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)

# --- directory truncation (contract to repo root, then last 3 segments) ---
if [ -n "$git_root" ]; then
  case "$cwd" in
    "$git_root") dir="$(basename "$git_root")" ;;
    "$git_root"/*) dir="$(basename "$git_root")${cwd#$git_root}" ;;
  esac
fi

IFS='/' read -r -a parts <<< "$dir"
total=${#parts[@]}
min_components=3
# absolute paths split with an empty leading element; don't count it
[ -z "${parts[0]}" ] && total=$((total - 1))

if [ "$total" -gt "$min_components" ]; then
  start=$((${#parts[@]} - min_components))
  dir_display=$(printf '/%s' "${parts[@]:$start}")
  dir_display="${dir_display#/}"
else
  dir_display="$dir"
fi

# --- git branch -------------------------------------------------------------
branch=""
if [ -n "$git_root" ]; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)
  [ -z "$branch" ] && branch=$(git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
fi

# --- git status (conflicted, ahead/behind, untracked, stashed, modified, staged) --
status_str=""
if [ -n "$git_root" ]; then
  conflicted=$(git -C "$cwd" --no-optional-locks diff --name-only --diff-filter=U 2>/dev/null | wc -l | tr -d ' ')
  staged=$(git -C "$cwd" --no-optional-locks diff --staged --name-only 2>/dev/null | wc -l | tr -d ' ')
  modified=$(git -C "$cwd" --no-optional-locks diff --name-only 2>/dev/null | wc -l | tr -d ' ')
  untracked=$(git -C "$cwd" --no-optional-locks ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' ')
  stashed=$(git -C "$cwd" --no-optional-locks stash list 2>/dev/null | wc -l | tr -d ' ')

  ahead=0
  behind=0
  upstream=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)
  if [ -n "$upstream" ]; then
    read -r behind ahead <<< "$(git -C "$cwd" --no-optional-locks rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)"
  fi

  [ "${conflicted:-0}" -gt 0 ] && status_str="${status_str}="
  [ "${ahead:-0}" -gt 0 ] && status_str="${status_str}⇡${ahead}"
  [ "${behind:-0}" -gt 0 ] && status_str="${status_str}⇣${behind}"
  [ "${untracked:-0}" -gt 0 ] && status_str="${status_str}?"
  [ "${stashed:-0}" -gt 0 ] && status_str="${status_str}\$"
  [ "${modified:-0}" -gt 0 ] && status_str="${status_str}!"
  [ "${staged:-0}" -gt 0 ] && status_str="${status_str}+"
fi

# --- render -----------------------------------------------------------------
printf '\033[1;36m%s\033[0m' "$dir_display"
if [ -n "$branch" ]; then
  printf ' on \033[1;35m %s\033[0m' "$branch"
fi
if [ -n "$status_str" ]; then
  printf ' \033[1;31m[%s]\033[0m' "$status_str"
fi
# Claude Code info, styled like a Starship "via" module: model + effort level
if [ -n "$model" ]; then
  printf ' via \033[1;33m%s\033[0m' "$model"
  [ -n "$effort" ] && printf ' \033[33m(%s)\033[0m' "$effort"
fi
# Context window usage: used tokens / window size (percent)
if [ -n "$ctx_pct" ]; then
  fmt_k() { awk -v n="$1" 'BEGIN{ if (n>=1000000) printf "%.1fM", n/1000000; else if (n>=1000) printf "%.0fk", n/1000; else printf "%d", n }'; }
  if [ -n "$ctx_tokens" ] && [ -n "$ctx_size" ]; then
    printf ' \033[2m| ctx: %s/%s (%.0f%%)\033[0m' "$(fmt_k "$ctx_tokens")" "$(fmt_k "$ctx_size")" "$ctx_pct"
  else
    printf ' \033[2m| ctx: %.0f%%\033[0m' "$ctx_pct"
  fi
fi
# Weekly (7-day) Claude subscription usage, dimmed like the rest of the line
if [ -n "$week_pct" ]; then
  printf ' \033[2m| 7d: %.0f%%\033[0m' "$week_pct"
fi
