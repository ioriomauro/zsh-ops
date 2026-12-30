# Shell integration for terminals inside the Kiro IDE.
# Loaded late, after the prompt and key bindings are defined.
# Costs about 140 ms, only in Kiro terminals (TERM_PROGRAM=kiro).

if [[ $TERM_PROGRAM == kiro ]] && (( $+commands[kiro] )); then
  typeset _kiro_integration
  _kiro_integration=$(kiro --locate-shell-integration-path zsh 2>/dev/null)
  [[ -r $_kiro_integration ]] && source "$_kiro_integration"
  unset _kiro_integration
fi
