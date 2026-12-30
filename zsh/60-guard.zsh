# Confirmation before mutating commands on production.
#
# kubectl, helm, helmfile, terraform, terragrunt and just are wrapped by shell
# functions. When the command matches a mutating pattern below and the target is
# production, it is shown and the shell asks for confirmation.
#
#   ZSH_GUARD=0          turn the guard off (for one command or the session)
#   command kubectl ...  bypasses the guard
#
# Production is decided by is_prod (zsh/35-context.zsh):
#   kubectl, helm        the kube context, or --context / --kube-context
#   helmfile             the same, or -e / --environment
#   terraform, terragrunt  the workspace of the current folder
#   just                 the kube context, the workspace, or an argument that
#                        looks like production (recipes decide their own target,
#                        so the arguments are the only hint available)
#
# Only the interactive shell is affected: scripts and agents that run their own
# non-interactive shell do not load this file. With no terminal to ask on, the
# command is refused.

: ${ZSH_GUARD:=1}

# Patterns are lists of consecutive arguments; each word is a glob.
# Edit the arrays to tune what is considered mutating.
(( $+ZSH_GUARD_KUBECTL )) || ZSH_GUARD_KUBECTL=(
  apply create delete edit patch replace scale run expose autoscale set
  'rollout restart' 'rollout undo' 'rollout pause' 'rollout resume'
  drain cordon uncordon taint label annotate
)
(( $+ZSH_GUARD_HELM )) || ZSH_GUARD_HELM=(
  install upgrade uninstall delete rollback
)
(( $+ZSH_GUARD_HELMFILE )) || ZSH_GUARD_HELMFILE=(
  apply sync destroy delete
)
(( $+ZSH_GUARD_TERRAFORM )) || ZSH_GUARD_TERRAFORM=(
  apply destroy import taint untaint force-unlock
  'state rm' 'state mv' 'state push' 'state replace-provider'
)
(( $+ZSH_GUARD_TERRAGRUNT )) || ZSH_GUARD_TERRAGRUNT=( $ZSH_GUARD_TERRAFORM )
(( $+ZSH_GUARD_JUST )) || ZSH_GUARD_JUST=(
  '*apply*' '*destroy*' '*delete*' '*deploy*'
)

typeset -g _guard_reason

# _guard_match ARRAY_NAME ARGS...
# Succeeds when ARGS contain one of the patterns of ARRAY_NAME.
_guard_match() {
  local -a patterns=( "${(@P)1}" ) args=( "${@:2}" ) words
  local pattern i j
  for pattern in $patterns; do
    words=( ${=pattern} )
    for (( i = 1; i + $#words - 1 <= $#args; i++ )); do
      for (( j = 1; j <= $#words; j++ )); do
        [[ $args[i+j-1] == ${~words[j]} ]] || continue 2
      done
      return 0
    done
  done
  return 1
}

# _guard_flag_value FLAG ARGS...
# Sets REPLY to the value of FLAG, written "FLAG value" or "FLAG=value".
_guard_flag_value() {
  local flag=$1; shift
  REPLY=
  while (( $# )); do
    case $1 in
      $flag=*) REPLY=${1#*=}; return 0 ;;
      $flag)   REPLY=$2; return 0 ;;
    esac
    shift
  done
  return 1
}

# Succeeds when the arguments ask for a dry run.
_guard_dry_run() {
  local arg
  for arg in "$@"; do
    [[ $arg == --dry-run || $arg == --dry-run=(client|server|true) ]] && return 0
  done
  return 1
}

# Each _guard_check_TOOL sets _guard_reason when the command needs confirmation.

_guard_check_kubectl() {
  _guard_match ZSH_GUARD_KUBECTL "$@" || return 0
  _guard_dry_run "$@" && return 0
  local ctx=$_ctx_kube_name
  _guard_flag_value --context "$@" && ctx=$REPLY
  is_prod $ctx && _guard_reason="kube context $ctx"
  return 0
}

_guard_check_helm() {
  _guard_match ZSH_GUARD_HELM "$@" || return 0
  _guard_dry_run "$@" && return 0
  local ctx=$_ctx_kube_name
  _guard_flag_value --kube-context "$@" && ctx=$REPLY
  is_prod $ctx && _guard_reason="kube context $ctx"
  return 0
}

_guard_check_helmfile() {
  _guard_match ZSH_GUARD_HELMFILE "$@" || return 0
  local ctx=$_ctx_kube_name env
  _guard_flag_value --kube-context "$@" && ctx=$REPLY
  if is_prod $ctx; then
    _guard_reason="kube context $ctx"
    return 0
  fi
  for env in --environment -e; do
    if _guard_flag_value $env "$@" && is_prod $REPLY; then
      _guard_reason="helmfile environment $REPLY"
      return 0
    fi
  done
  return 0
}

_guard_check_terraform() {
  _guard_match ZSH_GUARD_TERRAFORM "$@" || return 0
  is_prod $_ctx_tf && _guard_reason="terraform workspace $_ctx_tf"
  return 0
}

_guard_check_terragrunt() {
  _guard_match ZSH_GUARD_TERRAGRUNT "$@" || return 0
  is_prod $_ctx_tf && _guard_reason="terraform workspace $_ctx_tf"
  return 0
}

_guard_check_just() {
  _guard_match ZSH_GUARD_JUST "$@" || return 0
  local arg
  if is_prod $_ctx_kube_name; then
    _guard_reason="kube context $_ctx_kube_name"
  elif is_prod $_ctx_tf; then
    _guard_reason="terraform workspace $_ctx_tf"
  else
    for arg in "$@"; do
      if is_prod $arg; then
        _guard_reason="argument $arg"
        break
      fi
    done
  fi
  return 0
}

# _guard_ask TOOL REASON ARGS...
# Shows the command and asks on the terminal. Returns 0 only on "y".
_guard_ask() {
  local tool=$1 reason=$2 reply
  shift 2
  print -u2 -P -- "%B%F{red}PRODUCTION%f%b  ${reason//\%/%%}"
  print -u2 -r -- "  \$ $tool ${(j: :)${(q)@}}"
  if ! { : < /dev/tty } 2>/dev/null; then
    print -u2 'No terminal to ask for confirmation. Aborted.'
    return 1
  fi
  if read -q "reply?Run it? [y/N] " < /dev/tty; then
    print -u2
    return 0
  fi
  print -u2
  print -u2 'Aborted.'
  return 1
}

_guard_run() {
  local tool=$1; shift
  if [[ $ZSH_GUARD != 0 ]]; then
    _guard_reason=
    _ctx_update
    _guard_check_$tool "$@"
    if [[ -n $_guard_reason ]]; then
      _guard_ask $tool "$_guard_reason" "$@" || return 1
    fi
  fi
  command $tool "$@"
}

kubectl()    { _guard_run kubectl "$@" }
helm()       { _guard_run helm "$@" }
helmfile()   { _guard_run helmfile "$@" }
terraform()  { _guard_run terraform "$@" }
terragrunt() { _guard_run terragrunt "$@" }
just()       { _guard_run just "$@" }
