# zsh configuration

Personal zsh setup built on [oh-my-zsh](https://ohmyz.sh/), for working with
Kubernetes, Terraform and AWS from many terminal windows at once. It gives a
prompt that shows where you are (git branch, kube context and namespace,
Terraform workspace), a per-shell kube context selector, a confirmation before
mutating commands on production, fuzzy history search, and no aliases from
oh-my-zsh plugins. A tmux configuration passes the kube context to new panes.

Status (2026-12-30): in use on the author's machine, tested in a sandbox and in
Docker.

Why things are built the way they are is in [docs/DESIGN.md](docs/DESIGN.md).

## Contents

- [Requirements](#requirements)
- [Install](#install)
- [Repository layout](#repository-layout)
- [Features](#features)
- [Configuration reference](#configuration-reference)
- [Testing](#testing)
- [Troubleshooting](#troubleshooting)
- [Differences from the previous setup](#differences-from-the-previous-setup)
- [Known gaps and roadmap](#known-gaps-and-roadmap)
- [Conventions](#conventions)

## Requirements

Required:
- zsh 5.9 (macOS system zsh works).
- oh-my-zsh installed in `~/.oh-my-zsh`. This repository does not install or
  update it. Tested against commit `fb8eb6c`.
- `just`, to run the repository recipes.

Optional. Each is used when present and skipped when absent:
- `kubectl`, `helm`, `helmfile`, `kustomize`, `terraform`, `terragrunt`, `aws`,
  `docker`, `bw`: completions. The production guard also wraps `kubectl`,
  `helm`, `helmfile`, `terraform`, `terragrunt` and `just`.
- `fzf` (0.48 or newer): fuzzy Ctrl-R, Ctrl-T, Alt-C, and the pickers of
  `kctx` and `kns`. Without it those fall back to a numbered menu.
- `fd`: faster file source for fzf.
- `tmux` 3.2 or newer (tested on 3.8b): for `tmux/tmux.conf`.
- `perl`: used by fzf to show multi-line history entries (present on macOS).
- `zsh-syntax-highlighting` (`brew install zsh-syntax-highlighting`): command
  line highlighting. Looked up in the Homebrew prefix, `/usr/share` and
  `/usr/share/zsh/plugins`.
- Docker: only for `just smoke-docker`.

Nothing here installs software. Install the optional tools yourself, for
example `brew install fzf fd`.

## Install

The loader `zshrc` is meant to be symlinked to `~/.zshrc`.

1. Keep a copy of the current setup (for example a tarball of `~/.zshrc`,
   `~/.tmux.conf` and `~/.env`).
2. Move the old files aside and link the loaders:
   ```zsh
   mv ~/.zshrc ~/.zshrc.old
   ln -s ~/my/oh-my-zsh-config/zshrc ~/.zshrc
   mv ~/.tmux.conf ~/.tmux.conf.old
   ln -s ~/my/oh-my-zsh-config/tmux/tmux.conf ~/.tmux.conf
   ```
   `just link` prints these commands without running them. The tmux link is
   optional.
3. Open a new terminal window. Existing windows keep their old configuration. A
   running tmux server keeps the old configuration until you reload it
   (prefix + `r`) or restart it.
4. Check: Ctrl-R opens fzf, `kctx --help` prints usage, and the prompt shows two
   lines. Inside tmux, `echo $TERM` prints `tmux-256color`.

Roll back:
```zsh
rm ~/.zshrc && mv ~/.zshrc.old ~/.zshrc
rm ~/.tmux.conf && mv ~/.tmux.conf.old ~/.tmux.conf
```

`~/.env` is still sourced (see `zsh/00-path-env.zsh`). It holds the pointers to
credential files and is not part of this repository. It must not set `TERM`:
inside tmux that overrides the value tmux gives its panes.

## Repository layout

```
zshrc                      loader: sources zsh/*.zsh in order
zsh/
  00-path-env.zsh          PATH, Homebrew, ~/.env
  05-completion-cache.zsh  generated completion scripts (runs before oh-my-zsh)
  10-omz.zsh               oh-my-zsh: plugins, theme, no aliases
  15-options.zsh           shell options (extended_glob)
  20-history.zsh           history options and ignore patterns
  25-line-editor.zsh       multi-line editing, comments, Ctrl-X Ctrl-E
  30-completion.zsh        terraform, terragrunt, aws completion, menu style
  35-context.zsh           kube context, Terraform workspace, is_prod
  40-fzf.zsh               fzf options, skip list, fd as file source
  50-kube.zsh              kctx, kns
  60-guard.zsh             confirmation on production
  70-aliases.zsh           k, tl, ta
  90-kiro.zsh              Kiro IDE terminal integration
  95-syntax-highlighting.zsh  command line highlighting (last module)
custom/themes/mio.zsh-theme  prompt
tmux/tmux.conf             tmux configuration, symlinked to ~/.tmux.conf
test/smoke.zsh             assertions run inside a shell that loaded the config
test/Dockerfile            clean Alpine image for the smoke test
justfile                   check, smoke, smoke-docker, link
docs/DESIGN.md             design decisions
```

Modules load in file-name order. The numbers matter: `05` must run before
oh-my-zsh (`10`) because its `compinit` scans the completion path once,
`35` provides the context functions that `40` to `60` and the theme use, and
`95` must be last because the highlighter wraps the zle widgets that exist when
it loads.

## Features

### Prompt

```
┌─[130]─[venv]─[mio@host]─[~/path]─[main*]─[tf:prod]─[k8s ctx:ns]─[4s]
└─[Ƶ]╼
```

| Segment | Shown when | Notes |
|---|---|---|
| `[130]` | the last command failed | red, the exit code |
| `[venv]` | a Python virtualenv is active | directory name; the parent folder for `.venv` or `venv` |
| `[user@host]` | always | yellow, red for root |
| `[~/path]` | always | green |
| `[main*]` | inside a git repository | cyan; `*` in yellow when the tree is dirty |
| `[tf:workspace]` | the folder has a `.terraform` directory | magenta |
| `[k8s ctx:ns]` | a kube context is set | blue; namespace `default` when empty; EKS ARNs are shortened to the cluster name |
| `[4s]` | the last command took 3 seconds or more | yellow; `1m 05s`, `1h 02m` for longer |

The Terraform workspace follows Terraform's own rules: `TF_WORKSPACE` first,
then the file `<data dir>/environment` (`.terraform` or `TF_DATA_DIR`), then
`default`. No `terraform` process is started.

The kube segment reads `KUBECONFIG` (default `~/.kube/config`). It runs
`kubectl config view` only when `KUBECONFIG` or the modification time of one of
its files changes, so it costs nothing on most prompts.

Production names turn bold red in the `tf:` and `k8s` segments. A name is
production when it contains `prod` or `production` as a separate word, matched
case-insensitively (`shop-prod-eks` yes, `product` no).

Multi-line commands continue with `│ `.

### Per-shell kube context: `kctx`, `kns`

`kubectl config use-context` rewrites the kubeconfig file, so with a shared
`~/.kube/config` it switches every open terminal. `kctx` avoids that.

```zsh
kctx              # pick a context (fzf, or a numbered menu without fzf)
kctx NAME         # switch to NAME
kctx --reset      # back to the original KUBECONFIG
kns [NAME]        # set the namespace; picks from the cluster when no name is given
```

`kctx` writes a kubeconfig that holds only the selected context
(`kubectl config view --minify --flatten`) and points `KUBECONFIG` to it. The
source kubeconfig and other shells are not touched.

- The private file can contain credentials. It is created with mode 600 in
  `~/.local/state/kctx` (mode 700) and removed when the shell exits. Files left
  by shells that died are removed on the next `kctx`.
- `KCTX_SOURCE` records the original kubeconfig, so `kctx` can be run again.
- `kns` only works after `kctx`. On a shared kubeconfig it refuses, because
  setting the namespace there would change it for every window.
- A child shell inherits `KUBECONFIG`. If the parent exits first, its private
  file is removed and the child loses its context.

### Production guard

`kubectl` (so `k` too), `helm`, `helmfile`, `terraform`, `terragrunt` and `just`
are shell functions that check the command before running it. When it matches a
mutating pattern and the target is production, the shell prints the reason and
the command and asks:

```
PRODUCTION  kube context shop-prod-eks
  $ kubectl delete pod web-1
Run it? [y/N]
```

Only `y` runs it. Any other key aborts with status 1.

What counts as production:

| Tool | Production when |
|---|---|
| `kubectl`, `helm` | the kube context, or `--context` / `--kube-context`, is production |
| `helmfile` | the same, or `-e` / `--environment` is production |
| `terraform`, `terragrunt` | the workspace of the current folder is production |
| `just` | the kube context or workspace is production, or any argument is (`just k8s-apply prod`) |

Default mutating patterns (each entry is a list of consecutive arguments, and
words may be globs):

| Variable | Patterns |
|---|---|
| `ZSH_GUARD_KUBECTL` | `apply create delete edit patch replace scale run expose autoscale set`, `rollout restart\|undo\|pause\|resume`, `drain cordon uncordon taint label annotate` |
| `ZSH_GUARD_HELM` | `install upgrade uninstall delete rollback` |
| `ZSH_GUARD_HELMFILE` | `apply sync destroy delete` |
| `ZSH_GUARD_TERRAFORM` | `apply destroy import taint untaint force-unlock`, `state rm\|mv\|push\|replace-provider` |
| `ZSH_GUARD_TERRAGRUNT` | same as terraform |
| `ZSH_GUARD_JUST` | `*apply*`, `*destroy*`, `*delete*`, `*deploy*` |

Behavior:
- `--dry-run`, `--dry-run=client` and `--dry-run=server` are not guarded.
- Inline `KUBECONFIG=file kubectl ...` and `TF_WORKSPACE=x terraform ...` are
  honored.
- `ZSH_GUARD=0 kubectl ...` skips the guard for one command. `export ZSH_GUARD=0`
  turns it off for the session. `command kubectl ...` bypasses it.
- The confirmation is read from `/dev/tty`. Without a terminal (for example an
  agent running `zsh -ic`) the command is refused.
- Scripts and non-interactive shells do not load this configuration, so they are
  not affected.
- The AWS profile is not used to detect production.

Limits: `just` recipes choose their own cluster, so a recipe that resolves to
production without "prod" in its arguments is not caught. `kubectl exec` and
`kubectl cp` are not guarded. `terraform -chdir=...` reads the workspace of the
current folder, not of the target.

### History

- `HISTFILE=~/.zsh_history`, `HISTSIZE` and `SAVEHIST` 100000. The existing
  history file is read as is.
- History is **not shared between live shells**. With one window per cluster,
  sharing would let the up arrow bring back a command typed for another cluster.
  Commands are appended to the file as they run (`inc_append_history`), so a
  new shell sees everything from earlier ones.
- Other options: timestamps, ignore consecutive duplicates, a leading space
  keeps a command out of history, extra blanks are removed, history expansion is
  shown before it runs.
- Not saved to the file: `ls`, `cd`, `cd -`, `pwd`, `exit`, `date`,
  commands ending in ` --help`, one- and two-character commands, and commands
  matching `*deploy*production*`.
- **Agent shells** (`TERM_PROGRAM=kiro` or `KIRO_SESSION_ID` set) neither read
  nor write the history file. Set `ZSH_SAVE_HISTORY=1` to opt out.

### Line editing

- `# comments` are accepted at the prompt.
- Ctrl-X Ctrl-E opens the current command line in `$EDITOR`, useful for long or
  multi-line commands.

### Shell options

`extended_glob` is on, as in the previous setup. The operators `^`, `~` and `#`
are patterns, so a literal one in an argument must be quoted: `git show 'HEAD^'`
instead of `git show HEAD^`, which fails with "no matches found".

### Syntax highlighting

When `zsh-syntax-highlighting` is installed, the command line is colored while
you type (`main`, `brackets` and `pattern` highlighters). Extra patterns:

| Pattern | Style |
|---|---|
| `rm -rf *` | bold white on red |
| `*deploy*production*` | bold white on red |
| `sudo *` | bold white |

The module is loaded last, and skipped when the plugin is not installed.

### Kiro terminals

Inside the Kiro IDE terminal (`TERM_PROGRAM=kiro`), the shell integration script
is located with `kiro --locate-shell-integration-path zsh` and sourced. This
costs about 140 ms and only happens in Kiro terminals.

### tmux

`tmux/tmux.conf`, linked to `~/.tmux.conf`. Key points:

- Prefix is Ctrl-A (Ctrl-A then `a` sends a literal Ctrl-A to the shell).
  `|` and `-` split side by side and stacked, `c` opens a window, all in the
  current directory. Prefix + `y` toggles synchronized input, `r` reloads the
  file, `m` toggles the mouse, `C-a C-a` goes to the last window.
- `TERM` inside panes is `tmux-256color`.
- Scrollback is 20000 lines per pane.
- **Copy mode:** prefix + Escape. Emacs keys. `M-w`, Enter and a mouse drag copy
  the selection to the macOS clipboard through `pbcopy`. Terminal.app does not
  support OSC 52, which tmux would otherwise use. Holding Option while dragging
  makes Terminal.app select text itself, outside tmux.
- **Kube context in new panes.** `kctx` and `kns` record their choice in the
  pane options `@kctx`, `@kns` and `@kctx_source`. The `|`, `-` and `c` bindings
  pass them to the new pane (`KCTX_INHERIT`, `KCTX_INHERIT_NS` and
  `KCTX_INHERIT_SOURCE`, set only while the pane is created), and the new shell
  runs `kctx` and `kns` again. Each pane has its own private kubeconfig, so
  closing one pane does not affect the others. A pane opened another way (for
  example `tmux new-window` from a shell) starts without a context: run `kctx`.

### fzf

Loaded through the oh-my-zsh `fzf` plugin when `fzf` is installed:

- Ctrl-R: fuzzy history. Multi-line entries are listed whole.
- Ctrl-T: files and directories. Alt-C: change directory.
- `**` + Tab: fuzzy path completion.

`zsh/40-fzf.zsh` sets an inline reverse layout (`--height=40% --reverse`) and a
skip list, `ZSH_FZF_SKIP`: `.git`, `node_modules`, `.terraform`,
`.terragrunt-cache`, `Library`, `.cache`, `.Trash`, `.oh-my-zsh`, `.docker`.
Without it, a bare `fzf` started in `~` walks the whole home folder including
symlinks, and does not finish in a useful time. fzf only lists files by itself
when it is not given input; for other uses pipe a list into it (`ls | fzf`).

With `fd` installed, fzf uses it as the source and the skip list becomes
`--exclude` options.

### Completions

- Generated by the tool itself and cached in `~/.cache/oh-my-zsh/completions`
  for `docker`, `kubectl`, `helm`, `helmfile`, `kustomize`, `just` and `bw`. A
  script is regenerated when it is missing or older than the tool binary.
- `terraform`, `terragrunt` and `aws` use the bash completion protocol
  (`complete -C`).
- `brew` and other tools that install to Homebrew's `site-functions` are found
  through the `FPATH` that `brew shellenv` sets.
- `kctx` completes context names.
- Matching is case-insensitive for lower-case input (typing `doc` also matches
  `Documents`), and results appear in a selectable menu.

To force a script to be regenerated, remove it from the cache folder.

### oh-my-zsh and aliases

Plugins loaded: `colored-man-pages`, `sudo` (press Esc twice to prefix the
command with `sudo`), `z` and, when installed, `fzf`.

oh-my-zsh library aliases for directories (`1`..`9`, `md`, `rd`, `l`, `ll`,
`la`, `lsa`, `...`), `grep`/`egrep`/`fgrep` and `_` are disabled. The `git`,
`docker`, `kubectl` and `terraform` plugins are not loaded because they define
many aliases.

Aliases defined: `k` (kubectl), `tl` (tmux list-session), `ta` (tmux
attach-session -t). From oh-my-zsh and zsh: `z` (jump to a frequent directory:
`z infra`), `history`, `ls` with colors, `run-help`, `which-command`.

Updates: oh-my-zsh reminds about updates (`omz update`) instead of asking at
shell start.

## Configuration reference

Set variables in `~/.env` or the session before the shell loads. Arrays
(`ZSH_GUARD_*`) cannot be exported, so set them in `~/.zshenv` or edit
`zsh/60-guard.zsh`.

| Variable | Default | Effect |
|---|---|---|
| `ZSH_GUARD` | `1` | `0` disables the production guard |
| `ZSH_GUARD_KUBECTL`, `_HELM`, `_HELMFILE`, `_TERRAFORM`, `_TERRAGRUNT`, `_JUST` | see [guard](#production-guard) | mutating patterns |
| `ZSH_PROD_PATTERN` | `prod` or `production` as a separate word | regex deciding what is production (matched against the lower-cased name) |
| `MIO_PROMPT_DURATION_MIN` | `3` | seconds before the duration segment appears |
| `ZSH_FZF_SKIP` | see [fzf](#fzf) | comma-separated directory names fzf never enters |
| `ZSH_SAVE_HISTORY` | unset | `1` saves history even in an agent shell |
| `KCTX_SOURCE` | set by `kctx` | the kubeconfig `kctx` selects from |
| `XDG_CACHE_HOME`, `XDG_STATE_HOME` | `~/.cache`, `~/.local/state` | where completions and the `kctx` files go |

Git behavior in the prompt is controlled by oh-my-zsh's own settings. In a very
large repository, `git config oh-my-zsh.hide-dirty 1` removes the dirty check.
The prompt uses synchronous git info (`zstyle ':omz:alpha:lib:git' async-prompt
no` in `zsh/10-omz.zsh`).

## Testing

All recipes run from the repository root.

| Recipe | What it does |
|---|---|
| `just check` | `zsh -n` on the loader, every module and the theme |
| `just smoke` | loads the configuration in an interactive zsh with a throwaway `HOME` and runs `test/smoke.zsh` |
| `just smoke 1` | the same as an agent shell (`KIRO_SESSION_ID` set) |
| `just smoke-docker` | the same in a clean Alpine container (zsh, git, just, kubectl, fzf, fd, perl, tmux, zsh-syntax-highlighting) with oh-my-zsh pinned |

`just smoke` leaves its sandbox in `$TMPDIR`. Nothing in `~` is changed.

The suite covers completion registration, history options, the prompt segments
and production coloring, `kctx` and `kns` (including two shells at once and
cleanup at exit), the guard for every wrapped tool, fzf key bindings and
skip list, `extended_glob`, the Kiro terminal integration, the highlighter
settings (the last only where the plugin is installed, so in Docker) and tmux
(the config loads without errors, `TERM` in a pane, pane options, and a split
inheriting the kube context and namespace in its own private kubeconfig). Terraform, helm and just are replaced by stub scripts, so no real
infrastructure is touched.

Not covered by the suite: the real `y/N` prompt (tested by hand through a
pseudo-terminal), the interactive fzf screens, the fzf pickers inside `kctx` and
`kns`, and the rendering of highlighted text (checked by hand in Docker: `rm -rf *`
is drawn bold white on red).

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| A new window looks the same as before | `~/.zshrc` is not linked yet, or the window was opened before. See [Install](#install). |
| `fzf` hangs when started in `~` | It is listing the whole folder. Use Ctrl-T (which has the skip list) or pipe input into it. |
| No kube segment in the prompt | No current context in `KUBECONFIG`, or `kubectl` is not on `PATH`. Check `kubectl config current-context`. |
| Prompt shows the wrong cluster after editing the kubeconfig | It refreshes on the next prompt after the file's modification time changes. |
| `kns: this shell uses a shared kubeconfig` | Run `kctx` first. |
| `No terminal to ask for confirmation. Aborted.` | The command was run without a controlling terminal. Run it in a terminal, or use `command` / `ZSH_GUARD=0` if you really mean it. |
| Commands are missing from history | Agent shell (`KIRO_SESSION_ID` or `TERM_PROGRAM=kiro`), a leading space, or an ignore pattern. See [History](#history). |
| Another window's command is missing with the up arrow | By design, history is not shared live. Use Ctrl-R, or open a new shell. |
| Completion for a tool is stale | Remove its file from `~/.cache/oh-my-zsh/completions` and open a new shell. |
| `TERM` is not `tmux-256color` inside tmux | Something overrides it, usually a `TERM` export in `~/.env` or another startup file. Remove it: the terminal and tmux set it themselves. |
| Text copied in tmux does not reach the macOS clipboard | Use `M-w`, Enter or a mouse drag in copy mode (they pipe to `pbcopy`). Plain selection with the mouse on needs Option held down. |
| A new tmux pane shows another cluster | It was opened without the bindings (`|`, `-`, `c`), so nothing was inherited. Run `kctx`. |
| `no matches found: HEAD^` (or `~`, `#` in an argument) | `extended_glob` is on. Quote the argument: `'HEAD^'`. |
| No highlighting while typing | `zsh-syntax-highlighting` is not installed. `brew install zsh-syntax-highlighting`, then open a new window. |

## Differences from the previous setup

The previous `~/.zshrc` and its helper files are in the backup tarball.

| Previous | Now |
|---|---|
| Theme `mio` with a static virtualenv value | Rewritten theme, same two-line look, with git, Terraform, kube, duration |
| Plugins `docker`, `terraform`, `virtualenv`, `history-search-multi-word`, `sudo`, `colored-man-pages` | `sudo`, `colored-man-pages`, `z`, `fzf` |
| `HISTCONTROL`, `HISTIGNORE`, `HISTFILESIZE` (bash variables, no effect in zsh) | zsh options and `HISTORY_IGNORE` |
| `share_history` (oh-my-zsh default) | Off, with `inc_append_history` |
| `zsh-syntax-highlighting` sourced from a path that does not exist (never active) | Loaded from the Homebrew prefix when installed; it was never active before |
| `rm -rf *`, `pacman`, `cower`, deploy highlight pattern | `rm -rf *`, `sudo *` and the deploy pattern kept; `pacman` and `cower` dropped |
| `complete -C terraform` and `source <(... completion zsh)` lines on every start | Cached completions, loaded only for installed tools |
| Completions for eksctl, kompose, cmctl, ykman, oci, scalingo, Outscale tools | Dropped |
| `alias pandoc-def`, `aws-mfa-yubikey` | Dropped |
| `PATH` entries `/opt/local/bin`, `~/.lmstudio/bin` | Dropped (directories do not exist) |
| `set -o extendedglob` | `extended_glob`, in `15-options.zsh` |
| Kiro shell integration line (`kiro --locate-shell-integration-path zsh`) | Same behavior, in `90-kiro.zsh` |
| `~/.env` exported `TERM=xterm-256color` | Removed from `~/.env`: it overrode the `TERM` that tmux gives its panes |
| `~/.tmux.conf` (2020): `screen-256color`, scrollback 5000, old `xterm-keys` and wheel bindings | `tmux/tmux.conf`: `tmux-256color`, scrollback 20000, `pbcopy` copy mode, kube context inheritance; same prefix and key bindings |

## Known gaps and roadmap

Open items:
- **Steering rules for agents** live outside this repository, in
  `~/.kiro/steering/`. `shell-hygiene.md` asks agents to keep commands out of
  the history, not to export variables or put secrets on command lines, and to
  mask secrets in output.
- **Outscale CLIs** (`osc-cli`, `oapi-cli`, `oks`) were removed from the shell
  and should run as isolated Python tools (`uv`). Not done.
- `bw` was not on `PATH` when this was written; its completion loads only when
  it is.
- **Terminal application:** Terminal.app has no true color. Not started. If it
  changes, add `RGB` to tmux's `terminal-features`.

## Conventions

- Commit messages follow Conventional Commits (`feat:`, `fix:`, `test:`,
  `docs:`), with a lower-case subject and no leading space.
- Work happens on short-lived branches off `main`. The author makes the
  commits. The remote is `origin` on GitHub.
- The repository never contains secrets. Credentials stay in files that
  `~/.env` loads.

## License

[MIT](LICENSE). This repository does not include oh-my-zsh, which is installed
separately and has its own license.
