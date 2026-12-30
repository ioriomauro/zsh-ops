# History. Runs after oh-my-zsh, which sets its own defaults.

HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000

setopt extended_history        # timestamp and duration in the file
setopt hist_expire_dups_first
setopt hist_ignore_dups
setopt hist_ignore_space       # a leading space keeps the command out of history
setopt hist_reduce_blanks
setopt hist_verify             # show the result of history expansion before running

# One terminal window per cluster: do not share history between live shells,
# otherwise Up-arrow can bring back a command typed in another cluster's window.
# Commands are still appended to the file as they are run.
unsetopt share_history
setopt inc_append_history

# Not written to the history file (a single pattern, alternatives in parentheses).
HISTORY_IGNORE='(ls|cd|cd -|pwd|exit|date|*deploy*production*|* --help|?|??)'

# Shells started by an agent (Kiro IDE terminal or Kiro CLI) do not read or
# write the history file. Set ZSH_SAVE_HISTORY=1 to opt out.
if [[ -z $ZSH_SAVE_HISTORY && ( $TERM_PROGRAM == kiro || -n $KIRO_SESSION_ID ) ]]; then
  unset HISTFILE
  SAVEHIST=0
fi
