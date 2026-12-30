# Environment context shown in the prompt and used by the production guard:
# kube context and namespace, Terraform workspace, and a production check.
# Everything here is cheap enough to run before every prompt.

zmodload -F zsh/stat b:zstat

# Names that look like production: "prod" or "production" delimited by
# anything that is not a letter or a digit. Matched in lower case.
typeset -g ZSH_PROD_PATTERN='(^|[^[:alnum:]])prod(uction)?([^[:alnum:]]|$)'

typeset -g _ctx_kube_key _ctx_kube_name _ctx_kube_display _ctx_kube_ns _ctx_tf

# is_prod NAME: succeeds when NAME looks like a production environment.
is_prod() {
  [[ -n $1 && ${1:l} =~ $ZSH_PROD_PATTERN ]]
}

# Kube context and namespace of the current KUBECONFIG.
# `kubectl config view` takes about 180 ms, so it runs only when KUBECONFIG or
# the modification time of one of its files changed.
_ctx_kube_update() {
  local -a files st
  local file key=$KUBECONFIG
  files=( ${(s.:.)${KUBECONFIG:-$HOME/.kube/config}} )
  for file in $files; do
    if zstat -A st -s -F '%s.%N' +mtime -- $file 2>/dev/null; then
      key+="|$st[1]"
    else
      key+="|-"
    fi
  done
  [[ $key == $_ctx_kube_key ]] && return 0

  _ctx_kube_key=$key
  _ctx_kube_name= _ctx_kube_display= _ctx_kube_ns=
  (( $+commands[kubectl] )) || return 0

  local out
  out=$(command kubectl config view --minify \
        -o 'jsonpath={.current-context}{"\n"}{.contexts[0].context.namespace}' 2>/dev/null) || return 0
  [[ -n $out ]] || return 0

  _ctx_kube_name=${out%%$'\n'*}
  [[ $out == *$'\n'* ]] && _ctx_kube_ns=${out#*$'\n'}
  # EKS contexts are ARNs: arn:aws:eks:REGION:ACCOUNT:cluster/NAME
  _ctx_kube_display=${_ctx_kube_name}
  [[ $_ctx_kube_name == arn:*:cluster/* ]] && _ctx_kube_display=${_ctx_kube_name##*:cluster/}
  return 0
}

# Terraform workspace, same rules as terraform itself: TF_WORKSPACE wins, then
# the file "environment" in the data directory, then "default". Empty when the
# current directory has no Terraform data directory.
_ctx_tf_update() {
  _ctx_tf=
  local dir=${TF_DATA_DIR:-.terraform}
  local -a lines
  [[ -d $dir ]] || return 0
  if [[ -n $TF_WORKSPACE ]]; then
    _ctx_tf=$TF_WORKSPACE
  elif [[ -r $dir/environment ]]; then
    lines=( "${(@f)$(<$dir/environment)}" )
    _ctx_tf=${lines[1]//[[:space:]]/}
  fi
  [[ -n $_ctx_tf ]] || _ctx_tf=default
}

_ctx_update() {
  _ctx_kube_update
  _ctx_tf_update
}
