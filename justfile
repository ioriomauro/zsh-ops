# Recipes for the zsh configuration.

repo := justfile_directory()

default:
    @just --list

# Syntax-check the loader and every module without executing them.
check:
    #!/usr/bin/env zsh
    set -e
    for f in {{repo}}/zshrc {{repo}}/zsh/*.zsh(N) {{repo}}/custom/themes/*.zsh-theme(N); do
      zsh -n "$f" && print "ok  ${f#{{repo}}/}"
    done

# Run test/smoke.zsh in an interactive zsh with a throwaway HOME (`just smoke 1` for an agent shell).
smoke agent="0":
    #!/usr/bin/env zsh
    # Real tools and ~/.oh-my-zsh are used read-only; caches go to the throwaway HOME.
    # KIRO_SESSION_ID is cleared, or set with agent=1, to test both history branches.
    set -e
    sandbox=$(mktemp -d "${TMPDIR:-/tmp}/zshcfg.XXXXXX")
    ln -s "$HOME/.oh-my-zsh" "$sandbox/.oh-my-zsh"
    ln -s "{{repo}}/zshrc" "$sandbox/.zshrc"
    print "sandbox: $sandbox"
    if [[ {{agent}} == 1 ]]; then env_opts=(); env_set=(KIRO_SESSION_ID=test); else env_opts=(-u KIRO_SESSION_ID); env_set=(); fi
    env $env_opts HOME="$sandbox" ZDOTDIR="$sandbox" XDG_CACHE_HOME="$sandbox/.cache" $env_set \
      zsh -ic "source {{repo}}/test/smoke.zsh"

# Run `smoke` in a clean Alpine container (needs the Docker daemon running).
smoke-docker:
    # oh-my-zsh is pinned in test/Dockerfile. Tools that are not in the image
    # (terraform, helm, aws) are skipped by the tests.
    docker build -q -t zsh-config-smoke -f {{repo}}/test/Dockerfile {{repo}}/test
    docker run --rm -v {{repo}}:/repo:ro zsh-config-smoke

# Print the commands that put this configuration in place. Nothing is changed.
link:
    @echo "ln -s {{repo}}/zshrc ~/.zshrc"
    @echo "ln -s {{repo}}/tmux/tmux.conf ~/.tmux.conf"
    @echo "# before that, move the existing files away: mv ~/.zshrc ~/.zshrc.old ; mv ~/.tmux.conf ~/.tmux.conf.old"
