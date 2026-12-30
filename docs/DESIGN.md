# Design: zsh configuration

## Scope

| Phase | Topic | Status |
|---|---|---|
| 1 | oh-my-zsh and `.zshrc` | in progress |
| 2 | tmux (`.tmux.conf`) | deferred |
| 3 | Terminal app choice and config | deferred |

Notes for later phases:
- `~/.env` exports `TERM`, which can interfere with tmux.
- Terminal.app has no true color support.

## Working context

- One Terminal.app window per cluster, many windows open at once.
- One tmux session per project, many panes per session.
- The cluster is selected with `just` recipes when the project has them,
  otherwise with `KUBECONFIG` (inline or exported).
- `kubectl config use-context` rewrites the shared `~/.kube/config` and would
  switch every other window. A context selector must be per shell.
- Secrets live in credential files that `~/.env` loads on demand. This
  repository never contains secrets.
- Agents run commands in the user's shell and pollute the history.

## Layout

```
zshrc                  loader, symlinked to ~/.zshrc
zsh/                   modules sourced in lexical order
  00-path-env.zsh      PATH, Homebrew, ~/.env
  05-completion-cache.zsh  generated completion scripts (before oh-my-zsh)
  10-omz.zsh           ZSH_CUSTOM, plugins, theme
  20-history.zsh       zsh-native history options
  25-line-editor.zsh   multi-line editing, comments, Ctrl-X Ctrl-E
  30-completion.zsh    bash-protocol completions (terraform, terragrunt, aws)
  35-context.zsh       kube context, Terraform workspace, is_prod
  40-fzf.zsh           fzf options, skip list, fd as file source
  50-kube.zsh          kctx, namespace helper
  60-guard.zsh         confirmation on production
  70-aliases.zsh       k, tl, ta
custom/themes/         oh-my-zsh theme (mio)
justfile               check, link, test in Docker
docs/
```

Tmux and terminal-app configuration get their own directories in later phases.

## oh-my-zsh

Keep the framework. Load only plugins that define no aliases: `fzf`, `sudo`,
`colored-man-pages`, `z`. Each plugin is checked for aliases before it is
enabled. `git`, `kubectl` and `docker` are not loaded, because they define
aliases (209 in `git`, 41 in `docker`). Docker completion comes from the cached
completions instead, and the git plugin's helper functions are not used.

## Prompt

Two lines, same look as today:

```
┌─[130]─[venv]─[mio@host]─[~/path]─[main*]─[tf:prod]─[k8s ctx:ns]─[4s]
└─[Ƶ]╼
```

- Exit code only when non-zero.
- Git branch, `*` when dirty.
- Terraform workspace read from `.terraform/environment` in the current
  folder. No process call. Shown only inside a Terraform folder.
- Kube context and namespace from a cache keyed on `KUBECONFIG` and its
  modification time. `kubectl config current-context` takes about 180 ms, which
  is too slow per prompt.
- Kube context, Terraform workspace: red when the name matches `prod|production`.
- Command duration only above 3 seconds.

## Guard (confirmation on production)

Wrapper functions for `kubectl`/`k`, `helm`, `helmfile`, `terraform`,
`terragrunt` and `just` (`zsh/60-guard.zsh`). They ask for confirmation when the
command matches a mutating pattern and the target is production. Patterns are
arrays at the top of the module (`ZSH_GUARD_KUBECTL`, ...), each entry a list of
consecutive arguments, globs allowed (`'rollout restart'`, `'*apply*'`).

Detection of production:
- `kubectl`, `helm`: the kube context, or `--context` / `--kube-context`.
- `helmfile`: the same, or `-e` / `--environment`.
- `terraform`, `terragrunt`: the workspace of the current folder.
- `just`: the kube context, the workspace, or an argument that looks like
  production. Recipes choose their own cluster (some justfiles set `KUBECONFIG`,
  some pass `--context` computed inside the recipe), so arguments such as
  `just k8s-apply prod` are the only hint available. A recipe that resolves to
  production without saying so is not caught.

Behavior:
- Dry runs (`--dry-run`, `--dry-run=client|server`) are not guarded.
- `ZSH_GUARD=0 cmd` skips the guard for one command, `command cmd` bypasses it.
- Inline `KUBECONFIG=file cmd` and `TF_WORKSPACE=x cmd` are honored.
- Confirmation is read from `/dev/tty`. Without a terminal the command is
  refused.
- The AWS profile is not used for detection. Scripts and non-interactive shells
  are not affected.

## Kube context selection

`kctx` gives the shell a private kubeconfig that holds only the selected context
(`kubectl config view --minify --flatten`), and exports `KUBECONFIG` pointing
to it. Other shells and the source file are untouched.

- `kctx` picks with `fzf` when installed, with a numbered menu otherwise.
- `kctx NAME` switches. `kctx --reset` returns to the original `KUBECONFIG`.
- The private file may contain credentials: mode 600 in a directory with mode
  700 (`~/.local/state/kctx`), removed at shell exit. Files of dead shells are
  pruned on the next `kctx`.
- `KCTX_SOURCE` is exported, so a child shell started from this one can run
  `kctx` again. A child inherits `KUBECONFIG` too, and loses its kubeconfig if
  the parent shell exits first.
- `kns [NAME]` sets the namespace in the private file. It refuses to run on a
  shared kubeconfig.

## History

- `SAVEHIST`, `HIST_IGNORE_DUPS`, `HIST_IGNORE_SPACE`, `HISTORY_IGNORE`
  (zsh variables, not the bash ones).
- No history written when `TERM_PROGRAM=kiro`.
- `INTERACTIVE_COMMENTS` on.
- Multi-line commands: native, plus Ctrl-X Ctrl-E to edit in `$EDITOR`.
- A steering rule for agents (not part of this repository) asks them to run
  commands with a leading space and not to export variables in the user's shell.

## Search and navigation

- `fzf` for Ctrl-R, Ctrl-T and Alt-C (oh-my-zsh `fzf` plugin, loaded when fzf
  is installed). Multi-line history entries are shown whole in the list.
  `zsh/40-fzf.zsh` sets `--height=40% --reverse` and a skip list
  (`ZSH_FZF_SKIP`: `.git`, `node_modules`, `.terraform`, `.terragrunt-cache`,
  `Library`, `.cache`, `.Trash`, `.oh-my-zsh`, `.docker`). Without it, fzf
  started in `~` walks the whole home folder, symlinks included.
- With `fd` installed, fzf uses it as file source (faster, honors
  `.gitignore`); the skip list is passed as `--exclude` options.
- `zsh-syntax-highlighting` loaded from the Homebrew path only if present.
- `z` plugin for directory jumping (`z infra`). `zoxide` is a possible later
  replacement.
- Each tool is installed only after the user agrees.

## Completions

Kept: docker, kubectl, terraform, terragrunt, aws, just, helm, helmfile, kustomize, bw,
ssh, brew. Each is generated once into `~/.cache/zsh/completions` and
regenerated when the binary changes. Loaded only if the tool exists.
Dropped: eksctl, kompose, cmctl, ykman, oci, scalingo, Outscale tools.

## Aliases

`k`, `tl`, `ta`. `pandoc-def` and `aws-mfa-yubikey` are dropped.

## Outscale CLIs

Move out of the shell configuration and run as isolated Python tools through
`uv`. Separate step, after the shell is done.

## Build plan

1. `feat/bootstrap`: skeleton, loader, `justfile`, path and env module.
2. `feat/history-completion`: history and cached completions.
3. `feat/prompt`: theme with git, kube, terraform workspace, duration, exit code.
4. `feat/kube-tools`: `kctx` and the production guard.
5. `feat/test-docker`: Docker recipe that sources the config in a clean zsh.
6. Switch-over: link `~/.zshrc`. A tarball backup of the previous setup exists
   in the home folder.

## Differences from the previous setup

- `/opt/local/bin` and `~/.lmstudio/bin` are not added to `PATH`: neither
  directory exists on this machine.
- `~/Library/Python/3.11/bin` is kept because it exists.
