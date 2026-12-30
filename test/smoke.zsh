# Assertions run inside an interactive zsh that loaded this configuration.
# Started by `just smoke`.

typeset -i failed=0
check() {  # check DESCRIPTION EXPRESSION
  if eval "$2" >/dev/null 2>&1; then print "ok   $1"; else print "FAIL $1"; failed+=1; fi
}

check "oh-my-zsh loaded"                    '(( $+functions[omz] ))'
check "completion cache dir in fpath"       '(( ${fpath[(Ie)$ZSH_CACHE_DIR/completions]} ))'
for tool in docker kubectl helm helmfile kustomize just; do
  (( $+commands[$tool] )) && check "completion registered: $tool" "[[ -n \${_comps[$tool]} ]]"
done
for tool in terraform terragrunt; do
  (( $+commands[$tool] )) && check "bash completion: $tool" "complete -p $tool"
done
(( $+commands[aws_completer] )) && check "bash completion: aws" 'complete -p aws'

if [[ -n $KIRO_SESSION_ID || $TERM_PROGRAM == kiro ]]; then
  check "agent shell: HISTFILE unset"       '[[ -z ${HISTFILE-} ]]'
  check "agent shell: SAVEHIST is 0"        '(( SAVEHIST == 0 ))'
else
  check "HISTFILE set"                      '[[ -n $HISTFILE ]]'
  check "SAVEHIST >= 100000"                '(( SAVEHIST >= 100000 ))'
fi
check "share_history off"                   '[[ ! -o share_history ]]'
check "inc_append_history on"               '[[ -o inc_append_history ]]'
check "hist_ignore_space on"                '[[ -o hist_ignore_space ]]'
check "interactive_comments on"             '[[ -o interactive_comments ]]'
check "Ctrl-X Ctrl-E bound"                 '[[ $(bindkey "^X^E") == *edit-command-line* ]]'

print -- "--- aliases defined after load:"
alias | cut -c1-80

exit $failed
