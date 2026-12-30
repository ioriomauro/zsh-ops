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

# Load the configuration in an interactive zsh with a throwaway HOME and run test/smoke.zsh.
# Real tools and ~/.oh-my-zsh are used read-only; caches go to the throwaway HOME.
# KIRO_SESSION_ID is cleared, or set with `just smoke 1`, to test both history branches.
smoke agent="0":
    #!/usr/bin/env zsh
    set -e
    sandbox=$(mktemp -d "${TMPDIR:-/tmp}/zshcfg.XXXXXX")
    ln -s "$HOME/.oh-my-zsh" "$sandbox/.oh-my-zsh"
    ln -s "{{repo}}/zshrc" "$sandbox/.zshrc"
    print "sandbox: $sandbox"
    if [[ {{agent}} == 1 ]]; then env_opts=(); env_set=(KIRO_SESSION_ID=test); else env_opts=(-u KIRO_SESSION_ID); env_set=(); fi
    env $env_opts HOME="$sandbox" ZDOTDIR="$sandbox" XDG_CACHE_HOME="$sandbox/.cache" $env_set \
      zsh -ic "source {{repo}}/test/smoke.zsh"

# Print the commands that put this configuration in place. Nothing is changed.
link:
    @echo "ln -s {{repo}}/zshrc ~/.zshrc"
    @echo "# before that, move the existing ~/.zshrc away (a tarball backup exists in ~)"
