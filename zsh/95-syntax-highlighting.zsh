# zsh-syntax-highlighting. Must be the last module: the plugin wraps the zle
# widgets that exist when it loads, so everything else is defined before it.
#
# Install on macOS with: brew install zsh-syntax-highlighting
# Skipped silently when the plugin is not installed.

typeset -a _zsh_hl_paths=(
  ${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh}
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
)
typeset _zsh_hl_file
for _zsh_hl_file in $_zsh_hl_paths; do
  [[ -r $_zsh_hl_file ]] && break
  _zsh_hl_file=
done

if [[ -n $_zsh_hl_file ]]; then
  ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets pattern)
  source "$_zsh_hl_file"

  # Dangerous or sensitive command lines stand out.
  ZSH_HIGHLIGHT_PATTERNS+=('rm -rf *' 'fg=white,bold,bg=red')
  ZSH_HIGHLIGHT_PATTERNS+=('sudo *' 'fg=white,bold')
  ZSH_HIGHLIGHT_PATTERNS+=('*deploy*production*' 'fg=white,bold,bg=red')
fi
unset _zsh_hl_paths _zsh_hl_file
