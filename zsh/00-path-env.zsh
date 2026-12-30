# PATH and base environment.

export LANG=en_US.UTF-8

# Keep PATH free of duplicates.
typeset -U path PATH

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

# First occurrence wins: personal bins, Homebrew, /usr/local, then the rest.
path=(
  "$HOME/bin"
  /opt/homebrew/bin
  /opt/homebrew/sbin
  /usr/local/bin
  $path
  "$HOME/.local/bin"
  "$HOME/Library/Python/3.11/bin"
)

# Drop entries that do not exist.
path=( ${^path}(N-/) )

# Personal environment. It only points to the files holding the real secrets.
# TODO(tmux phase): ~/.env exports TERM, which can interfere with tmux.
[[ -r "$HOME/.env" ]] && source "$HOME/.env"
