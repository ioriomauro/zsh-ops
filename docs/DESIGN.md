# Design decisions

How the configuration works and how to use it is in the [README](../README.md).
This document records why it is built this way, and what was rejected.

## Working context

The decisions below follow from how the author works:

- One Terminal.app window per cluster, many windows open at once.
- One tmux session per project, many panes per session.
- The cluster is chosen with `just` recipes when the project has them,
  otherwise with `KUBECONFIG` (inline or exported).
- Production clusters and workspaces have `prod` or `production` in the name.
- Secrets live in credential files that `~/.env` loads on demand. The repository
  never contains secrets.
- Agents run commands in the user's shell and pollute its history.
- Tools are installed only after the user agrees, and never by this
  repository.

## Scope

| Phase | Topic | Status |
|---|---|---|
| 1 | oh-my-zsh and `~/.zshrc` | implemented, tested, in use |
| 2 | tmux (`~/.tmux.conf`) | implemented, tested |
| 3 | Terminal application | not started |

Terminal.app has no true color support. If the terminal changes, tmux needs an
`RGB` entry in `terminal-features`.

## Keep oh-my-zsh, load almost nothing from it

The framework supplies the plugin loader, `compinit` handling and the `fzf`,
`z`, `sudo` and `colored-man-pages` plugins. Plugins are loaded only when they
define no aliases (checked in their sources). The `git` plugin defines 209
aliases and `docker` 41; their useful parts are completion (replaced by cached
completions) and a few functions (not wanted). oh-my-zsh library aliases are
turned off through `zstyle ':omz:lib:<name>' aliases no`.

Alternative rejected: dropping oh-my-zsh for plain zsh. It would work, but the
author asked to keep it and the cost of keeping it is small.

## Numbered modules instead of one `.zshrc`

`zshrc` sources `zsh/*.zsh` in order. Each file does one thing and can be
removed on its own (the guard, for example). Order constraints:

- `05` before `10`: oh-my-zsh runs `compinit` once, so generated completion
  scripts must exist and be on the `fpath` before it.
- `35` before `40` to `60` and the theme: they call `is_prod` and read the
  context variables.
- `20` and `30` after `10`: they override oh-my-zsh defaults and need
  `compinit` to have run.

## Per-shell kube context (`kctx`)

Problem: `kubectl config use-context` rewrites the kubeconfig, so with a shared
`~/.kube/config` it silently changes the context of every other window.

Chosen: `kctx` writes a private kubeconfig with only the selected context
(`config view --minify --flatten`) and points `KUBECONFIG` to it. Nothing is
shared, so there is nothing to race on. Tested with two shells at once.

Alternatives:
- `kubie`: the same idea as a tool. Rejected to keep the behavior in the
  repository and avoid another dependency.
- `kubectx`/`use-context` with discipline: depends on the user never forgetting.
- Pass `--context` on every command: this is what the guard also looks for, but
  it does not give the shell a state the prompt can show.

Consequence: the private file may hold credentials (tokens, certificates),
hence mode 600 in a 700 directory, removal at exit, and pruning of files from
dead shells. `kns` refuses to run on a shared kubeconfig for the same reason.

## Prompt reads the kube context from a cache

`kubectl config current-context` takes about 180 ms here, too slow for every
prompt. The prompt keeps the last result and refreshes it only when the value
of `KUBECONFIG` or the modification time (with nanoseconds) of one of its files
changes. The Terraform workspace is read from `.terraform/environment` without
starting `terraform`, following the rules in Terraform's source
(`TF_WORKSPACE`, then the file, then `default`).

Git info is synchronous. oh-my-zsh's asynchronous mode only works when the
prompt string literally contains `$(git_prompt_info)`; the theme builds its
segments in a hook, so async would show nothing.

The kube segment uses the text `k8s` instead of a glyph, because the font of
the terminal could not be checked.

## Production guard

Chosen: shell functions named like the tools, calling `command <tool>` after a
check. They run in the interactive shell only.

Alternatives:
- A `preexec` hook that inspects the typed line: sees pipelines and aliases but
  cannot cancel a command cleanly, and re-parses the line.
- Real wrappers in `PATH`: also affect scripts and agents, which is a bigger
  blast radius than requested.

Decisions:
- Production is decided by name (`is_prod`) from the kube context and the
  Terraform workspace. The AWS profile is not used.
- For `just`, recipes choose their own cluster (some set `KUBECONFIG`, some pass
  a `--context` computed inside the recipe), so the shell state is not enough.
  Arguments that look like production are used as an extra hint. Recipes that
  hide the target are not caught; this is documented, not solved.
- Confirmation is read from `/dev/tty`, and the command is refused when there is
  no terminal (fail closed).
- The guard is meant to be tuned: patterns are arrays, `ZSH_GUARD=0` turns it
  off, and removing `60-guard.zsh` removes it. The author asked to be able to
  drop it if it becomes too loud.

## History

- oh-my-zsh's default `share_history` is turned off, replaced by
  `inc_append_history`. With one window per cluster, shared history lets the up
  arrow bring back a command typed for another cluster.
- The previous setup used bash variables (`HISTCONTROL`, `HISTIGNORE`,
  `HISTFILESIZE`) that zsh ignores. The equivalents are the zsh options and
  `HISTORY_IGNORE`.
- Agent shells do not read or write the history file. They are detected by
  `TERM_PROGRAM=kiro` or `KIRO_SESSION_ID`. `KIRO_SESSION_ID` was found in the
  environment of a Kiro CLI session; whether the Kiro IDE terminal sets either
  variable was not verified.
- A steering rule for agents (run commands with a leading space, do not export
  variables in the user's shell) would complement this. It lives outside this
  repository.

## fzf

A bare `fzf` in `~` walks the whole home folder, symlinks included. Its
built-in walker defaults to `file,follow,hidden` and skips only `.git` and
`node_modules`. The module therefore sets a skip list that also applies to
Ctrl-T and Alt-C. With `fd` installed, `fd` becomes the file source and the same
list is passed as `--exclude`.

Multi-line history entries needed no extra work: the fzf history widget (with
`perl`) already lists them whole. A preview window was considered and not added.

## Completions

Running `<tool> completion zsh` at every shell start is slow. Scripts are
generated once into `~/.cache/oh-my-zsh/completions` and refreshed when the
tool binary is newer. Each tool is skipped when not installed. `terraform`,
`terragrunt` and `aws` have no zsh generator and use the bash completion
protocol through `bashcompinit`.

Dropped: eksctl, kompose, cmctl, ykman, oci, scalingo, Outscale tools. The
Outscale CLIs are to move out of the shell and run as isolated Python tools
through `uv` (not done).

## Options, highlighting and Kiro integration

- `extended_glob` stays on because the previous setup had it. Its cost is that a
  literal `^`, `~` or `#` in an argument must be quoted (`git show 'HEAD^'`).
  It lives in its own module (`15-options.zsh`) so it can be removed.
- Syntax highlighting is a separate last module. The plugin wraps the zle widgets
  that exist when it loads, so any module that defines widgets or key bindings
  must come before it. The previous setup looked for the plugin in
  `/usr/local/share`, where Homebrew on Apple Silicon does not install it, so it
  was never active. The module looks in the Homebrew prefix, `/usr/share` and
  `/usr/share/zsh/plugins`, and does nothing when the plugin is absent. The
  `pacman` and `cower` patterns were dropped; `rm -rf *`, `sudo *` and the
  deploy pattern were kept.
- The Kiro IDE terminal integration is sourced last and only when
  `TERM_PROGRAM=kiro`, as before. `kiro --locate-shell-integration-path zsh`
  takes about 140 ms, which is why it is not run in other terminals.

## tmux

The existing configuration (2020) loaded cleanly on tmux 3.8b; its obsolete
options were only in comments. The changes are about `TERM`, the clipboard and
the kube context.

- **`TERM`.** tmux gives its panes the value of `default-terminal`. A `TERM`
  export in `~/.env` made every new zsh inside tmux report `xterm-256color`
  instead (checked in a throwaway server: a plain process saw `screen-256color`,
  a new zsh saw `xterm-256color`). The export was removed from `~/.env`. The
  terminal and tmux set `TERM` themselves, so nothing needs it. `default-terminal`
  is now `tmux-256color`, which exists on macOS.
- **Clipboard.** `set-clipboard external` needs OSC 52, which Terminal.app does
  not support. Copy mode pipes to `pbcopy` instead. Option-drag still works
  because Terminal.app then selects outside tmux.
- **Kube context in new panes.** Environment variables set in one pane are not
  inherited by panes created later: tmux gives new panes the server's
  environment. `kctx` therefore records its choice in pane options, and the
  split and new-window bindings hand it to the new pane, whose shell runs
  `kctx` again. The alternative of sharing one private kubeconfig between panes
  was rejected: the file belongs to the shell that created it and is removed
  when that shell exits, which would break the other panes.
- **How the values travel.** `split-window -e` does not expand formats (tested:
  the new pane got the literal `#{@kctx}`). `set-environment -F` does. The
  bindings set the three variables in the session environment with
  `set-environment -F`, create the pane, and unset them. A new pane started any
  other way sees nothing.
- **Pane target.** `set-option -p` without `-t` changed the active pane of the
  session instead of the pane running the command, even with `TMUX_PANE` set.
  The shell code always passes `-t "$TMUX_PANE"`. A test checks that other
  panes are left alone.
- **Format context in bindings.** When a binding runs, `#{@kctx}` is read from
  the pane the key was pressed in. The tests start a command client, so they
  select the window first.

## Testing

`test/smoke.zsh` runs inside a shell that loaded the real configuration. It
runs with a throwaway `HOME` that links to the real oh-my-zsh read-only, so the
user's files, history and cache are never touched. External tools that could
change infrastructure are replaced by stub scripts. The same suite runs in an
Alpine container with oh-my-zsh pinned, which also showed that nothing depends
on macOS-only behavior.

Verified by hand and not part of the suite: the real confirmation prompt
(through a pseudo-terminal), the fzf screens, and refusal without a terminal.

## Differences from the previous setup

The list is in the README, section "Differences from the previous setup".
