# Loader for the zsh configuration in this repository.
# Symlink this file to ~/.zshrc (see `just link`). Modules in zsh/ are
# sourced in lexical order, so the numeric prefix defines the load order.

ZSH_CONFIG_DIR="${${(%):-%x}:A:h}"

for module in "$ZSH_CONFIG_DIR"/zsh/*.zsh(N); do
  source "$module"
done
unset module
