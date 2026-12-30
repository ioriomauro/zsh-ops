# Command line editing, for long and multi-line commands.

# Allow `# comment` lines at the prompt.
setopt interactive_comments

# Ctrl-X Ctrl-E opens the current command line in $EDITOR.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line
