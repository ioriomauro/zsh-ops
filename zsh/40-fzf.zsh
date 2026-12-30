# fzf defaults. The key bindings (Ctrl-R, Ctrl-T, Alt-C) and completion come
# from the oh-my-zsh fzf plugin, which is loaded in 10-omz.zsh when fzf exists.
(( $+commands[fzf] )) || return 0

# Directory names never entered when fzf lists files. Without a skip list, fzf
# started in ~ walks ~/Library, ~/.cache and every .terraform folder, following
# symlinks. Comma-separated, matched at any depth.
: ${ZSH_FZF_SKIP:=.git,node_modules,.terraform,.terragrunt-cache,Library,.cache,.Trash,.oh-my-zsh,.docker}

if [[ $FZF_DEFAULT_OPTS != *--walker-skip* ]]; then
  export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:+$FZF_DEFAULT_OPTS }--height=40% --reverse --walker-skip=$ZSH_FZF_SKIP"
fi

# With fd installed, use it as the file source: it is faster and honors
# .gitignore. The skip list is passed as exclusions because fd, unlike the fzf
# walker option above, does not read FZF_DEFAULT_OPTS.
if (( $+commands[fd] )); then
  typeset _fzf_fd="fd --hidden --follow ${(j: :)${(@)${(s:,:)ZSH_FZF_SKIP}/#/--exclude }}"
  export FZF_DEFAULT_COMMAND="$_fzf_fd --type f"
  export FZF_CTRL_T_COMMAND="$_fzf_fd"
  export FZF_ALT_C_COMMAND="$_fzf_fd --type d"
  unset _fzf_fd
fi
