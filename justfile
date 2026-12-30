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

# Print the commands that put this configuration in place. Nothing is changed.
link:
    @echo "ln -s {{repo}}/zshrc ~/.zshrc"
    @echo "# before that, move the existing ~/.zshrc away (a tarball backup exists in ~)"
