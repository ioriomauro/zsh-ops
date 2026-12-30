# oh-my-zsh framework.
# Only plugins that define no aliases are loaded (checked in their sources).

export ZSH="$HOME/.oh-my-zsh"

# Custom themes and plugins live in this repository.
ZSH_CUSTOM="$ZSH_CONFIG_DIR/custom"

# The theme arrives with the prompt work (feat/prompt).
ZSH_THEME=""

COMPLETION_WAITING_DOTS="true"
HIST_STAMPS="%d/%m/%y %T"

# Remind about updates instead of asking at shell start.
zstyle ':omz:update' mode reminder

# Disable the aliases that oh-my-zsh libraries define (1..9, md, rd, l, ll, la,
# lsa, ..., `_`, grep/egrep/fgrep). Core behavior such as auto_cd stays.
zstyle ':omz:lib:directories' aliases no
zstyle ':omz:lib:misc' aliases no
zstyle ':omz:lib:grep' aliases no

plugins=(
  colored-man-pages
  sudo
  virtualenv
  z
)

# fzf prints an error at startup when the binary is missing.
(( $+commands[fzf] )) && plugins+=(fzf)

source "$ZSH/oh-my-zsh.sh"
