# Shell functions for interactive zsh, sourced from ~/.zshrc via ~/.tkhwang-shell.zsh.
# Managed by tkhwang-dotfiles/shell; edit here, not in ~/.zshrc.

# Display the current path after changing the directory (cd).
function cd {
  builtin cd "$@" || return
  # 터미널에서 직접 칠 때만 목록 표시(스크립트·파이프·Claude Code 셸에서는 생략)
  if [[ -t 1 && -z $CLAUDECODE ]]; then
    pwd
    if (( $+commands[eza] )); then eza -lF; else ls -lF; fi
  fi
  return 0
}
