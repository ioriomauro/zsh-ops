#!/usr/bin/env zsh
# Two-line prompt:
#
# ┌─[130]─[venv]─[user@host]─[~/dir]─[branch*]─[tf:workspace]─[k8s ctx:ns]─[4s]
# └─[Ƶ]╼
#
# Exit code only when non-zero. Terraform workspace only in a Terraform folder.
# Kube context and Terraform workspace turn bold red in production (see
# is_prod in zsh/35-context.zsh). Duration only above MIN seconds.

setopt PROMPT_SUBST
autoload -Uz add-zsh-hook
zmodload zsh/datetime

: ${MIO_PROMPT_DURATION_MIN:=3}

export VIRTUAL_ENV_DISABLE_PROMPT=1

ZSH_THEME_GIT_PROMPT_PREFIX="[%F{cyan}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%f]"
ZSH_THEME_GIT_PROMPT_DIRTY="%F{yellow}*"
ZSH_THEME_GIT_PROMPT_CLEAN=""

typeset -g _mio_cmd_start _mio_top

_mio_preexec() {
  _mio_cmd_start=$EPOCHREALTIME
}

# _mio_segment COLOR PROD_CHECK TEXT: appends "[TEXT]" to seg, red and bold
# when PROD_CHECK is a name that is_prod accepts.
_mio_segment() {
  local color=$1 name=$2 text=${3//\%/%%}
  if is_prod "$name"; then
    seg+=("[%B%F{red}${text}%f%b]")
  else
    seg+=("[%F{$color}${text}%f]")
  fi
}

_mio_precmd() {
  local -a seg
  local venv text

  # Python virtualenv: its directory name, or the parent for .venv and venv.
  if [[ -n $VIRTUAL_ENV ]]; then
    venv=${VIRTUAL_ENV:t}
    [[ $venv == (.venv|venv) ]] && venv=${VIRTUAL_ENV:h:t}
    seg+=("[%F{magenta}${venv//\%/%%}%f]")
  fi

  seg+=("[%(!.%F{red}.%F{yellow})%n@%m%f]")
  seg+=("[%F{green}%~%f]")

  text=$(git_prompt_info)
  [[ -n $text ]] && seg+=("$text")

  _ctx_update
  [[ -n $_ctx_tf ]] && _mio_segment magenta "$_ctx_tf" "tf:$_ctx_tf"
  if [[ -n $_ctx_kube_name ]]; then
    _mio_segment blue "$_ctx_kube_name" "k8s ${_ctx_kube_display}:${_ctx_kube_ns:-default}"
  fi

  if [[ -n $_mio_cmd_start ]]; then
    local -i elapsed=$(( EPOCHREALTIME - _mio_cmd_start ))
    _mio_cmd_start=
    if (( elapsed >= MIO_PROMPT_DURATION_MIN )); then
      local -i h=$(( elapsed / 3600 )) m=$(( elapsed % 3600 / 60 )) s=$(( elapsed % 60 ))
      if (( h )); then text="${h}h ${(l:2::0:)m}m"
      elif (( m )); then text="${m}m ${(l:2::0:)s}s"
      else text="${s}s"
      fi
      seg+=("[%F{yellow}${text}%f]")
    fi
  fi

  _mio_top=${(j:─:)seg}
}

add-zsh-hook preexec _mio_preexec
add-zsh-hook precmd _mio_precmd

PROMPT='┌─%(?..[%F{red}%?%f]─)${_mio_top}'$'\n''└─[Ƶ]╼ '
PROMPT2='│ '
