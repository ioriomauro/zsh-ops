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

print -- "--- prompt"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zshcfg-prompt.XXXXXX")

check "theme precmd hook registered"        '(( ${precmd_functions[(Ie)_mio_precmd]} ))'
check "prompt starts with box drawing"      '[[ $PROMPT == "┌─"* ]]'

# Terraform workspace: shown only in a folder with a data directory.
mkdir -p $tmp/tf/.terraform $tmp/plain
cd $tmp/plain && _mio_precmd
check "no tf segment outside Terraform"     '[[ $_mio_top != *"tf:"* ]]'
cd $tmp/tf && print staging >| .terraform/environment && _mio_precmd
check "tf workspace from environment file"  '[[ $_mio_top == *"[%F{magenta}tf:staging%f]"* ]]'
print production >| .terraform/environment && _mio_precmd
check "tf production is bold red"           '[[ $_mio_top == *"[%B%F{red}tf:production%f%b]"* ]]'
: >| .terraform/environment && _mio_precmd
check "tf default with empty file"          '[[ $_mio_top == *"tf:default"* ]]'
TF_WORKSPACE=prod _mio_precmd
check "TF_WORKSPACE wins"                   '[[ $_mio_top == *"tf:prod"* ]]'
_mio_precmd
check "is_prod: prod, production, a-prod-b" 'is_prod prod && is_prod production && is_prod a-prod-b'
check "is_prod: not product/reprod"         '! is_prod product && ! is_prod reproduction && ! is_prod ""'

# Kube context: per-shell KUBECONFIG, refreshed when the file changes.
if (( $+commands[kubectl] )); then
  export KUBECONFIG=$tmp/kubeconfig
  kubectl config set-cluster c --server=https://127.0.0.1:1 >/dev/null
  kubectl config set-credentials u --token=t >/dev/null
  kubectl config set-context team-prod --cluster=c --user=u --namespace=apps >/dev/null
  kubectl config set-context team-dev --cluster=c --user=u >/dev/null
  kubectl config use-context team-prod >/dev/null
  cd $tmp/plain && _mio_precmd
  check "kube prod context bold red + ns"   '[[ $_mio_top == *"[%B%F{red}k8s team-prod:apps%f%b]"* ]]'
  kubectl config use-context team-dev >/dev/null; _mio_precmd
  check "kube context refresh on change"    '[[ $_mio_top == *"[%F{blue}k8s team-dev:default%f]"* ]]'
  kubectl config set-context --current --namespace=other >/dev/null; _mio_precmd
  check "kube namespace refresh on change"  '[[ $_mio_top == *"k8s team-dev:other"* ]]'
  kubectl config set-context arn:aws:eks:eu-west-1:1:cluster/shop-eks --cluster=c --user=u >/dev/null
  kubectl config use-context arn:aws:eks:eu-west-1:1:cluster/shop-eks >/dev/null; _mio_precmd
  check "EKS ARN shortened"                 '[[ $_mio_top == *"k8s shop-eks:"* ]]'
  KUBECONFIG=$tmp/missing _mio_precmd
  check "no kube segment without context"   '[[ $_mio_top != *"k8s "* ]]'
  unset KUBECONFIG
fi

# Duration: only at or above the threshold.
_mio_cmd_start=$(( EPOCHREALTIME - 5 )); _mio_precmd
check "duration shown above threshold"      '[[ $_mio_top == *"[%F{yellow}5s%f]"* ]]'
_mio_cmd_start=$(( EPOCHREALTIME - 1 )); _mio_precmd
check "duration hidden below threshold"     '[[ $_mio_top != *"yellow}1s"* ]]'
_mio_cmd_start=$(( EPOCHREALTIME - 3725 )); _mio_precmd
check "duration formatted as hours"         '[[ $_mio_top == *"1h 02m"* ]]'

# Git: branch and dirty marker.
git init -q $tmp/repo && cd $tmp/repo && git checkout -q -b smoke-branch 2>/dev/null
_mio_precmd
check "git branch shown, clean"             '[[ $_mio_top == *"[%F{cyan}smoke-branch%f]"* ]]'
touch dirty && _mio_precmd
check "git dirty marker shown"              '[[ $_mio_top == *"smoke-branch%F{yellow}*%f]"* ]]'

check "prompt expands without error"        'print -P -- "$PROMPT"'
cd $HOME
print -- "(files left in $tmp)"

print -- "--- aliases defined after load:"
alias | cut -c1-80

exit $failed
