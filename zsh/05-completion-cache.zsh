# Cached completion scripts.
#
# Must run before oh-my-zsh: its compinit scans the fpath only once.
# oh-my-zsh adds "$ZSH_CACHE_DIR/completions" to the fpath by itself.
#
# A script is generated when it is missing or older than the tool binary,
# so a tool upgrade refreshes it on the next shell start. Tools that are not
# installed are skipped.

ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/oh-my-zsh"
[[ -d "$ZSH_CACHE_DIR/completions" ]] || mkdir -p "$ZSH_CACHE_DIR/completions"

# _cached_completion TOOL COMMAND...
# Runs COMMAND and stores its output as the completion function for TOOL.
_cached_completion() {
  local tool=$1; shift
  local bin=${commands[$tool]}
  [[ -n $bin ]] || return 0

  local dest="$ZSH_CACHE_DIR/completions/_$tool"
  [[ -s $dest && ! $bin -nt $dest ]] && return 0

  local tmp="$dest.$$"
  if "$@" >| "$tmp" 2>/dev/null && [[ -s $tmp ]]; then
    mv -f "$tmp" "$dest"
  else
    rm -f "$tmp"
  fi
}

_cached_completion docker   docker completion zsh
_cached_completion kubectl  kubectl completion zsh
_cached_completion helm     helm completion zsh
_cached_completion helmfile helmfile completion zsh
_cached_completion kustomize kustomize completion zsh
_cached_completion just     just --completions zsh
_cached_completion bw       bw completion --shell zsh
