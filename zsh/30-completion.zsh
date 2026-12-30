# Completion behavior and tools that use the bash completion protocol.
# Runs after oh-my-zsh, so compinit has already been called.

autoload -U +X bashcompinit && bashcompinit

(( $+commands[terraform] ))    && complete -o nospace -C "${commands[terraform]}" terraform
(( $+commands[terragrunt] ))   && complete -o nospace -C "${commands[terragrunt]}" terragrunt
(( $+commands[aws_completer] )) && complete -C "${commands[aws_completer]}" aws

# Case-insensitive matching and a selectable menu.
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' menu select
