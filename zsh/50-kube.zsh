# Per-shell kube context selection.
#
# `kubectl config use-context` rewrites the kubeconfig file, so with a shared
# ~/.kube/config it switches the context of every open terminal. kctx instead
# gives this shell a private kubeconfig that holds only the selected context,
# and points KUBECONFIG to it. Other shells and the source file are untouched.
#
#   kctx            pick a context (fzf if installed, a numbered menu otherwise)
#   kctx NAME       switch to NAME
#   kctx --reset    go back to the original KUBECONFIG
#   kns [NAME]      set the namespace of the current context (needs kctx first)
#
# The private file can contain credentials, so it is created with mode 600 in a
# directory with mode 700, and removed when the shell exits.
#
# Inside tmux, kctx and kns also record the choice in the pane options @kctx,
# @kns and @kctx_source. The splits and new windows bound in tmux/tmux.conf pass
# them to the new pane as KCTX_INHERIT, KCTX_INHERIT_NS and KCTX_INHERIT_SOURCE,
# and the end of this file applies them. Each pane keeps its own private file.

autoload -Uz add-zsh-hook

typeset -g _kctx_dir=${XDG_STATE_HOME:-$HOME/.local/state}/kctx
typeset -g _kctx_file=$_kctx_dir/kubeconfig.$$

# Contexts of the source kubeconfig, one per line.
_kctx_contexts() {
  KUBECONFIG=${KCTX_SOURCE:-${KUBECONFIG:-$HOME/.kube/config}} \
    command kubectl config get-contexts -o name 2>/dev/null
}

# Remove private kubeconfigs left by shells that no longer exist.
_kctx_prune() {
  local file
  for file in $_kctx_dir/kubeconfig.<->(N); do
    kill -0 ${file##*.} 2>/dev/null || command rm -f -- $file
  done
}

_kctx_cleanup() {
  command rm -f -- $_kctx_file
}
add-zsh-hook zshexit _kctx_cleanup

# Pane options for the tmux integration. The pane is always given with -t:
# without it tmux picked the active pane of the session, not this one.
_kctx_tmux_set() {
  [[ -n $TMUX && -n $TMUX_PANE ]] && command tmux set-option -pq -t "$TMUX_PANE" "$1" "$2" 2>/dev/null
  return 0
}
_kctx_tmux_unset() {
  [[ -n $TMUX && -n $TMUX_PANE ]] && command tmux set-option -pqu -t "$TMUX_PANE" "$1" 2>/dev/null
  return 0
}

kctx() {
  case $1 in
    -h|--help)
      print 'usage: kctx [NAME | --reset]'
      return 0 ;;
    --reset)
      if [[ -z $KCTX_SOURCE ]]; then
        print 'kctx: nothing to reset'
        return 0
      fi
      if [[ $KCTX_SOURCE == $HOME/.kube/config ]]; then
        unset KUBECONFIG
      else
        export KUBECONFIG=$KCTX_SOURCE
      fi
      unset KCTX_SOURCE
      command rm -f -- $_kctx_file
      _kctx_tmux_unset @kctx; _kctx_tmux_unset @kns; _kctx_tmux_unset @kctx_source
      return 0 ;;
  esac

  local -a names=( ${(f)"$(_kctx_contexts)"} )
  if (( ! $#names )); then
    print -u2 'kctx: no contexts found'
    return 1
  fi

  local name=$1
  if [[ -z $name ]]; then
    if (( $+commands[fzf] )); then
      name=$(print -rl -- $names | fzf --height=40% --reverse --prompt='context> ') || return 1
    else
      local PS3='context number: '
      select name in $names; do
        [[ -n $name ]] && break
      done
    fi
    [[ -n $name ]] || return 1
  fi
  if (( ! ${names[(Ie)$name]} )); then
    print -u2 "kctx: unknown context: $name"
    return 1
  fi

  local source=${KCTX_SOURCE:-${KUBECONFIG:-$HOME/.kube/config}}
  _kctx_prune
  mkdir -p $_kctx_dir && chmod 700 $_kctx_dir
  if ! ( umask 077
         KUBECONFIG=$source command kubectl config view --minify --flatten --context=$name >| $_kctx_file ) \
     || [[ ! -s $_kctx_file ]]; then
    command rm -f -- $_kctx_file
    print -u2 "kctx: cannot extract context: $name"
    return 1
  fi
  export KCTX_SOURCE=$source KUBECONFIG=$_kctx_file
  _kctx_tmux_set @kctx "$name"
  _kctx_tmux_set @kctx_source "$source"
  _kctx_tmux_unset @kns
  return 0
}

# Completion: contexts of the source kubeconfig.
_kctx() {
  local -a names=( ${(f)"$(_kctx_contexts)"} )
  compadd -a names
}
(( $+functions[compdef] )) && compdef _kctx kctx

kns() {
  if [[ $KUBECONFIG != $_kctx_file ]]; then
    print -u2 'kns: this shell uses a shared kubeconfig, run kctx first'
    return 1
  fi
  local ns=$1
  if [[ -z $ns ]]; then
    local -a namespaces=( ${(f)"$(command kubectl get namespaces -o name 2>/dev/null)"} )
    namespaces=( ${namespaces#namespace/} )
    if (( ! $#namespaces )); then
      print -u2 'kns: cannot list namespaces'
      return 1
    fi
    if (( $+commands[fzf] )); then
      ns=$(print -rl -- $namespaces | fzf --height=40% --reverse --prompt='namespace> ') || return 1
    else
      local PS3='namespace number: '
      select ns in $namespaces; do
        [[ -n $ns ]] && break
      done
    fi
    [[ -n $ns ]] || return 1
  fi
  command kubectl config set-context --current --namespace=$ns >/dev/null
  _kctx_tmux_set @kns "$ns"
  return 0
}

# A pane opened by the tmux bindings inherits the context of the pane it was
# opened from: select the same context here, so this pane gets its own file.
if [[ -n $KCTX_INHERIT ]]; then
  [[ -n $KCTX_INHERIT_SOURCE ]] && export KCTX_SOURCE=$KCTX_INHERIT_SOURCE
  if kctx "$KCTX_INHERIT" 2>/dev/null && [[ -n $KCTX_INHERIT_NS ]]; then
    kns "$KCTX_INHERIT_NS"
  fi
fi
unset KCTX_INHERIT KCTX_INHERIT_NS KCTX_INHERIT_SOURCE
