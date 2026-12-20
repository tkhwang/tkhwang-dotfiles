# tkhwang-dotfiles


## Apply

```bash
./apply.sh             # apply every section, in order
./apply.sh script      # only the named sections
./apply.sh --list      # list sections
```

Each section prints a bold `[*] <section> ────` line, after a blank line, and then one line per step: `[*]` information, `[+]` positive (changed or succeeded), `[-]` negative (failed). A failing section does not stop the rest; the exit status is 1 if any failed. Sections are listed in `sections=(...)` in [`apply.sh`](apply.sh); output helpers are in [`lib/log.sh`](lib/log.sh).

| section | runs |
| ------- | ---- |
| script | `./shell/apply.sh` |
| coding-agent/statusline | `./coding-agent/statusline/statusline.sh apply` |
| coding-agent/mco | `./coding-agent/mco/apply.sh` |
| terminal/herdr | `./terminal/herdr/apply.sh` |

## Install basic

- homebrew
- nvm

## Shell

* [oh-my-zsh](https://subicura.com/mac/dev/shell.html#oh-my-zsh-%E1%84%89%E1%85%A5%E1%86%AF%E1%84%8E%E1%85%B5)
* prompt: [starship](https://starship.rs/)
* vim : [NvChat](https://nvchad.com/)

## Application

* Terminal : [warp](https://www.warp.dev/)

```
brew install --cask warp
```
* [Raycast](https://www.raycast.com/)
* Window management : [loop](https://github.com/MrKai77/Loop)
* Taskbar : [hidden](https://github.com/dwarvesf/hidden)

## Herdr

[Herdr](https://herdr.dev) config lives in [`terminal/herdr/config.toml`](terminal/herdr/config.toml) and is symlinked into `~/.config/herdr/config.toml`, so herdr updates can't silently wipe customizations — any drift shows up in `git status`.

```bash
./terminal/herdr/apply.sh   # backup existing file, symlink, validate, reload
```

Notable customizations (herdr >= 0.8.2):

- `theme.custom.active_row_bg` — makes the current repo/branch row visible in the left pane (the old `surface_dim` override stopped working in 0.8.2, which switched active rows to this dedicated key)
- `theme.custom.teal` — turns the "agent waiting for you" indicator red

## Herdr app

The [Herdr app](https://herdr.dev/core/) setup lives in [tkhwang-herdr-mods](https://github.com/tkhwang/tkhwang-herdr-mods). The split: whatever installs into `~/.config/herdr-app` (mods, `layouts/main-dev.json`, `settings.json`, `keys.json`) belongs there, and everything else stays here, including [`terminal/herdr/`](terminal/herdr/), which is the herdr TUI config.

The two repos share one file format. `herdr-dev.sh watch` writes `~/.local/state/herdr-dev/<folder path>.json`, and `ports.js` in the `better-spaces` mod (used by `main-dev`) and its fallback `spaces-dev` reads it. A change to that JSON's fields needs both repos changed together.

The dev-tab scripts in [`scripts/projects/fullstack-multi-repo/`](scripts/projects/fullstack-multi-repo/) (`herdr-dev.sh`, `agent-dev.sh`, `dev-ports.sh`, …) run from the monask-fullstack root:

```bash
./scripts/projects/fullstack-multi-repo/apply.sh [<monask-fullstack>]   # copy changed scripts to the root (default ~/git/job/monask-fullstack), install into task folders
```

## mco

[mco](https://github.com/mco-org/mco) workflow helpers live in [`coding-agent/mco/mco-workflow.zsh`](coding-agent/mco/mco-workflow.zsh), symlinked to `~/.mco-workflow.zsh` and sourced from `~/.zshrc`.

```bash
./coding-agent/mco/apply.sh   # backup existing file, symlink, add source line to ~/.zshrc
```

Workflow: spec → 접근안 수집 (mco) → plan 작성 (claude) → plan review (mco) → plan 보강 (claude) → 구현 (mco) → 구현 리뷰 (mco). Providers are always the first argument.

```bash
mco-plan-draft claude,codex,grok plans/auth.spec.md   # independent short approaches -> plans/auth.drafts.md
mco-plan-review codex,grok plans/auth.md              # plan review + debate -> plans/auth.debate.md
mco-code-impl codex plans/auth.md                     # implement (write mode)
mco-code-review codex,grok main --plan plans/auth.md  # review git diff vs base ref (default: main)
```

`-n` = dry-run; other `--xxx` flags pass through to mco. File args accept a partial name (`insight`, `insight precedence`): one match runs directly, several open fzf (terminal) or list candidates (non-interactive). Artifacts go to `reports/mco/<task-id>/`.

## Coding agent status lines

Status line settings of coding agents live in [`coding-agent/statusline/`](coding-agent/statusline/), one folder per agent. Only the status line part of each config file is stored, and `apply` replaces only that part, so the rest of the config (projects, trust, unrelated MCP servers, …) stays machine-local. Scripts are copied as whole files.

| agent  | config part (repo file)                                      | script                                            |
| ------ | ------------------------------------------------------------ | ------------------------------------------------- |
| claude | `.statusLine` in `~/.claude/settings.json` (`statusline.json`) | `~/.claude/statusline-command.sh`, `~/.claude/statusline-repo-first.sh` |
| codex  | `[tui] status_line, status_line_use_colors, status_line_provider` in `~/.codex/config.toml` (`statusline.toml`) | Optional `codex/statusline.py` provider|
| grok   | `[ui.status_line]` in `~/.grok/config.toml` (`statusline.toml`) | `~/.grok/statusline.sh`                           |

```bash
./coding-agent/statusline/statusline.sh backup [claude|codex|grok ...]   # ~ -> repo
./coding-agent/statusline/statusline.sh apply  [claude|codex|grok ...]   # repo -> ~, changed files saved as .bak-<timestamp>
./coding-agent/statusline/statusline.sh diff   [claude|codex|grok ...]   # repo vs ~
```

No agent name means every agent. Needs `jq`.

Claude runs `bash ~/.claude/statusline-repo-first.sh` directly.

### Codex footer

Use Codex CLI 0.179.0 or later, where custom status lines are on by default. Run `./coding-agent/statusline/statusline.sh apply codex` with Python 3 installed. When the saved provider is `tkhwang-statusline`, apply sets its MCP command and arguments using the current checkout path. Keep the checkout in place or rerun apply after moving it.

Start a new Codex CLI session. The custom footer shows available fields in one row, wrapping on narrow terminals. For example, `repo │ main │ GPT-5.5 │ medium │ ctx 20% │ 5h 32% (2h10m) │ 7d 13% (4h05m)`. Percentages show usage and turn yellow at 50% and red at 80%. Times indicate how long until each limit resets. Select **Default status line** to switch back. Run `./coding-agent/statusline/statusline.sh backup codex` to save a new selection.

## Font

* install [programming fonts](https://github.com/mhartington/dotfiles/tree/main/config/fonts)
    - monolisa
* [monaspace](https://monaspace.githubnext.com/)


## Shell script

Shell functions live in [`shell/shell.zsh`](shell/shell.zsh), symlinked to `~/.tkhwang-shell.zsh` and sourced from `~/.zshrc`. Edit the repo file, not `~/.zshrc`.

```bash
./shell/apply.sh   # backup existing file, symlink, remove old inline cd from ~/.zshrc, add source line
```

- `cd` — after changing the directory, prints `pwd` and `eza -lF`, but only when a person types it in a terminal: it stays quiet when stdout is not a terminal (scripts, pipes) or inside Claude Code (`$CLAUDECODE`). Exit status is `cd`'s own, so `cd dir && ...` in scripts is unaffected.