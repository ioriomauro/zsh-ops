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

print -- "--- kube tools"
src=$tmp/src-kubeconfig
export KUBECONFIG=$src
kubectl config set-cluster c --server=https://127.0.0.1:1 >/dev/null
kubectl config set-credentials u --token=t >/dev/null
kubectl config set-context dev --cluster=c --user=u --namespace=d >/dev/null
kubectl config set-context team-prod --cluster=c --user=u --namespace=apps >/dev/null
kubectl config use-context dev >/dev/null
src_before=$(<$src)

kctx team-prod
check "kctx: KUBECONFIG is the private file"   '[[ $KUBECONFIG == $_kctx_file ]]'
check "kctx: file mode 600, dir mode 700"      '[[ $(zstat -s +mode $_kctx_file) == -rw------- && $(zstat -s +mode $_kctx_dir) == drwx------ ]]'
check "kctx: context switched"                 '[[ $(command kubectl config current-context) == team-prod ]]'
check "kctx: only that context in the file"    '[[ $(command kubectl config get-contexts -o name) == team-prod ]]'
check "kctx: source kubeconfig unchanged"      '[[ $(<$src) == $src_before ]]'
kctx dev
check "kctx: switch again, from the source"    '[[ $(command kubectl config current-context) == dev && $KCTX_SOURCE == $src ]]'
check "kctx: unknown context rejected"         '! kctx does-not-exist'
kns staging
check "kns: namespace set in private file"     '[[ $(command kubectl config view --minify -o jsonpath="{..namespace}") == staging ]]'
check "kns: source kubeconfig unchanged"       '[[ $(<$src) == $src_before ]]'
private=$KUBECONFIG
kctx --reset
check "kctx --reset: original KUBECONFIG"      '[[ $KUBECONFIG == $src && -z $KCTX_SOURCE && ! -e $private ]]'
check "kns refuses on a shared kubeconfig"     '! kns whatever'

# The private file is removed when the shell exits.
leftover=$(zsh -ic 'kctx team-prod; print -r -- "KC=$KUBECONFIG"' 2>/dev/null | awk '/^KC=/{sub(/^KC=/,""); print}')
check "kctx: private file removed at exit"     '[[ -n $leftover && ! -e $leftover ]]'

# Two shells at the same time, each with its own context, same source file.
( zsh -ic 'kctx team-prod; sleep 1; command kubectl config current-context' 2>/dev/null | awk '/^(dev|team-prod)$/' >| $tmp/a.out ) &
( zsh -ic 'sleep 0.3; kctx dev; sleep 1; command kubectl config current-context' 2>/dev/null | awk '/^(dev|team-prod)$/' >| $tmp/b.out ) &
wait
check "two shells keep their own context"      '[[ $(<$tmp/a.out) == team-prod && $(<$tmp/b.out) == dev && $(<$src) == $src_before ]]'

print -- "--- production guard"
_asked=0
_guard_ask() { _asked=1; return 1 }   # the real one reads /dev/tty
asked() { _asked=0; "$@" >/dev/null 2>&1; return $(( ! _asked )) }   # succeeds when the guard asked

mkdir -p $tmp/bin
for tool in terraform terragrunt helm helmfile just; do
  print -r -- $'#!/bin/sh\necho RAN "$0" "$@"' >| $tmp/bin/$tool
  chmod +x $tmp/bin/$tool
done
path=( $tmp/bin $path ); rehash

cd $tmp/plain
kctx team-prod
check "guard: kubectl delete, prod context"    'asked kubectl delete pod x'
check "guard: k alias goes through the guard"  '_asked=0; eval "k delete pod x" >/dev/null 2>&1; (( _asked ))'
check "guard: kubectl -n x rollout restart"    'asked kubectl -n foo rollout restart deploy/x'
check "guard: kubectl get is not guarded"      '! asked kubectl get pods'
check "guard: dry-run is not guarded"          '! asked kubectl delete pod x --dry-run=client'
check "guard: ZSH_GUARD=0 disables it"         '! ZSH_GUARD=0 asked kubectl delete pod x'
cp $_kctx_file $tmp/prod-kubeconfig
kctx dev
check "guard: kubectl delete, dev context"     '! asked kubectl delete pod x'
check "guard: --context flag to prod"          'asked kubectl --context=team-prod delete pod x'
check "guard: inline KUBECONFIG to prod"       'KUBECONFIG=$tmp/prod-kubeconfig asked kubectl delete pod x'
check "guard: helm upgrade --kube-context prod" 'asked helm upgrade r c --kube-context team-prod'
check "guard: helm upgrade, dev context"       '! asked helm upgrade r c'
check "guard: helmfile -e prod apply"          'asked helmfile -e prod apply'
check "guard: helmfile -e dev apply"           '! asked helmfile -e dev apply'
check "guard: helmfile diff -e prod"           '! asked helmfile -e prod diff'
check "guard: just k8s-apply prod"             'asked just k8s-apply prod'
check "guard: just tf-apply production"        'asked just tf-apply production'
check "guard: just k8s-plan prod"              '! asked just k8s-plan prod'
check "guard: just apply dev"                  '! asked just apply dev'
kctx team-prod
check "guard: just apply, prod context"        'asked just apply'
kctx dev

mkdir -p $tmp/tfp/.terraform && cd $tmp/tfp && print production >| .terraform/environment
check "guard: terraform apply, prod workspace" 'asked terraform apply'
check "guard: terraform state rm, prod"        'asked terraform state rm aws_x.y'
check "guard: terragrunt run-all apply, prod"  'asked terragrunt run-all apply'
check "guard: terraform plan is not guarded"   '! asked terraform plan'
check "guard: terraform workspace select"      '! asked terraform workspace select dev'
print dev >| .terraform/environment
check "guard: terraform apply, dev workspace"  '! asked terraform apply'
check "guard: inline TF_WORKSPACE=prod"        'TF_WORKSPACE=prod asked terraform apply'
print -- "--- fzf"
if (( $+commands[fzf] )); then
  check "fzf: Ctrl-R bound to the fzf widget"      '[[ $(bindkey "^R") == *fzf-history-widget* ]]'
  check "fzf: Ctrl-T bound to the fzf widget"      '[[ $(bindkey "^T") == *fzf-file-widget* ]]'
  check "fzf: walker skip list in default options" '[[ $FZF_DEFAULT_OPTS == *--walker-skip=*Library* ]]'

  # fzf lists files only when it reads from a terminal, so run it in a pty.
  zmodload zsh/zpty
  mkdir -p $tmp/walk/Library/x $tmp/walk/.terraform/y $tmp/walk/keep $tmp/walk/.hid
  touch $tmp/walk/Library/x/a $tmp/walk/.terraform/y/b $tmp/walk/keep/c $tmp/walk/.hid/d
  typeset -a listed
  typeset _line
  zpty fzfwalk "cd ${(q)tmp}/walk && fzf --filter="
  while zpty -r fzfwalk _line; do listed+=( ${_line%$'\r\n'} ); done
  zpty -d fzfwalk 2>/dev/null
  check "fzf: listing is not empty"               '(( $#listed ))'
  check "fzf: lists files outside skipped dirs"   '(( ${listed[(Ie)keep/c]} ))'
  check "fzf: lists hidden dirs not in the list"  '(( ${listed[(Ie).hid/d]} ))'
  check "fzf: skips Library and .terraform"       '(( ! ${#${(M)listed:#(Library|.terraform)/*}} ))'
  if (( $+commands[fd] )); then
    check "fzf: fd is the file source"              '[[ $FZF_CTRL_T_COMMAND == fd\ * && $FZF_CTRL_T_COMMAND == *"--exclude Library"* ]]'
    check "fzf: fd command skips Library"           '[[ -z $(cd $tmp/walk && eval "$FZF_CTRL_T_COMMAND" | awk "/Library|.terraform/") ]]'
  fi
else
  print -- "(fzf not installed, skipped)"
fi

print -- "--- shell options, Kiro terminal, syntax highlighting"
check "extended_glob on"                        '[[ -o extended_glob ]]'

# Kiro terminal: the integration script is found with `kiro` and sourced.
# The stub goes to $HOME/bin (the sandbox HOME), which 00-path-env.zsh puts first in PATH.
mkdir -p $HOME/bin
print -r -- "KIRO_INTEGRATION_LOADED=1" >| $tmp/kiro-integration.zsh
print -r -- $'#!/bin/sh\necho '"$tmp/kiro-integration.zsh" >| $HOME/bin/kiro
chmod +x $HOME/bin/kiro
kiro_term=$(env TERM_PROGRAM=kiro zsh -ic 'print -r -- "RESULT=${KIRO_INTEGRATION_LOADED-no}"' 2>/dev/null | awk '/^RESULT=/')
other_term=$(env TERM_PROGRAM=Apple_Terminal zsh -ic 'print -r -- "RESULT=${KIRO_INTEGRATION_LOADED-no}"' 2>/dev/null | awk '/^RESULT=/')
check "kiro integration sourced in a Kiro terminal"  '[[ $kiro_term == RESULT=1 ]]'
check "kiro integration not sourced elsewhere"       '[[ $other_term == RESULT=no ]]'

if (( $+functions[_zsh_highlight] )); then
  check "highlighting: highlighters"            '[[ ${(j: :)ZSH_HIGHLIGHT_HIGHLIGHTERS} == "main brackets pattern" ]]'
  check "highlighting: rm -rf * is red"         '[[ ${ZSH_HIGHLIGHT_PATTERNS[rm -rf *]} == *bg=red* ]]'
  check "highlighting: production deploy is red" '[[ ${ZSH_HIGHLIGHT_PATTERNS[*deploy*production*]} == *bg=red* ]]'
else
  print -- "(zsh-syntax-highlighting not installed, skipped)"
fi

print -- "--- tmux"
if (( $+commands[tmux] )); then
  tconf=$ZSH_CONFIG_DIR/tmux/tmux.conf
  ts=smoke$$
  tm() { command tmux -L $ts "$@" }
  kenv_bindings() { tm list-keys -T prefix | awk '($4=="|" || $4=="-" || $4=="c") && /set-environment -F KCTX_INHERIT/ {n++} END{print n+0}' }
  tm -f /dev/null new-session -d -s base "sleep 120"
  check "tmux: config loads without errors"       'tm source-file $tconf'
  check "tmux: default-terminal is tmux-256color" '[[ $(tm show -gv default-terminal) == tmux-256color ]]'
  check "tmux: prefix is C-a"                     '[[ $(tm show -gv prefix) == C-a ]]'
  check "tmux: | - c bindings inherit the kube context" '[[ $(kenv_bindings) == 3 ]]'
  check "tmux: copy mode feeds pbcopy"            '[[ $(tm list-keys -T copy-mode | awk "/pbcopy/{n++} END{print n+0}") == 3 ]]'

  # TERM seen by a new zsh inside a pane.
  rm -f $tmp/pane-term
  tm new-window -d "zsh -ic 'print -r -- \$TERM >| $tmp/pane-term' 2>/dev/null"
  for (( i = 0; i < 60; i++ )); do [[ -s $tmp/pane-term ]] && break; sleep 0.2; done
  check "tmux: new zsh in a pane keeps TERM=tmux-256color" '[[ $(<$tmp/pane-term) == tmux-256color ]]'

  # Kube context inheritance: pane A selects a context and namespace, a split from A gets its own private file.
  rm -f $tmp/pane-a $tmp/pane-b
  export KUBECONFIG=$src
  tm new-window -d -n a "zsh -ic 'print -r -- \$TMUX_PANE \$TMUX >| $tmp/pane-a.tmux; kctx team-prod; kns apps2; print -r -- \$KUBECONFIG >| $tmp/pane-a; sleep 60' 2>$tmp/pane-a.err"
  for (( i = 0; i < 60; i++ )); do [[ -s $tmp/pane-a ]] && break; sleep 0.2; done
  pa=$(tm list-panes -t a -F '#{pane_id}' | head -1)
  for (( i = 0; i < 30; i++ )); do [[ -n $(tm show -pqv -t $pa @kns) ]] && break; sleep 0.2; done
  check "tmux: kctx and kns recorded in the pane that ran them" '[[ $(tm show -pqv -t $pa @kctx) == team-prod && $(tm show -pqv -t $pa @kns) == apps2 && $(tm show -pqv -t $pa @kctx_source) == $src ]]'
  check "tmux: other panes are not touched"       '[[ -z $(tm show -pqv -t %0 @kctx) ]]'
  tm select-window -t a \; kenv-set \; split-window -d -h -t $pa "zsh -ic 'print -r -- \$KUBECONFIG >| $tmp/pane-b; kubectl config current-context >> $tmp/pane-b; kubectl config view --minify -o jsonpath={..namespace} >> $tmp/pane-b; print >> $tmp/pane-b; sleep 5' 2>/dev/null" \; kenv-unset
  for (( i = 0; i < 80; i++ )); do [[ -r $tmp/pane-b && $(wc -l < $tmp/pane-b) -ge 3 ]] && break; sleep 0.2; done
  pb=("${(@f)$(<$tmp/pane-b)}")
  check "tmux: split inherits the context and namespace" '[[ $pb[2] == team-prod && $pb[3] == apps2 ]]'
  check "tmux: split has its own private kubeconfig"     '[[ -n $pb[1] && $pb[1] != $(<$tmp/pane-a) && $pb[1] != $src ]]'
  check "tmux: inherit variables are not left behind"    '[[ $(tm show-environment KCTX_INHERIT 2>&1) == *unknown* ]]'
  tm kill-server 2>/dev/null
  unset KUBECONFIG
else
  print -- "(tmux not installed, skipped)"
fi

cd $HOME
print -- "(files left in $tmp)"

print -- "--- aliases defined after load:"
alias | cut -c1-80

exit $failed
