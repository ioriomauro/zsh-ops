# Shell options that oh-my-zsh does not set.

# Extended glob operators: ^ (negation), ~ (exclusion), # (repetition).
# The previous setup had it on. Side effect: a literal ^ or ~ in an argument
# must be quoted, for example `git show 'HEAD^'`.
setopt extended_glob
