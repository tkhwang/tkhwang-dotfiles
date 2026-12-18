# Shell functions for interactive zsh, sourced from ~/.zshrc via ~/.tkhwang-shell.zsh.
# Managed by tkhwang-dotfiles/shell; edit here, not in ~/.zshrc.

# Display the current path after changing the directory (cd).
function cd {
  builtin cd "$@" || return
  # 터미널에서 직접 칠 때만 목록 표시(스크립트·파이프·Claude Code 셸에서는 생략)
  [[ -t 1 && -z $CLAUDECODE ]] && { pwd; eza -lF; }
  return 0
}
