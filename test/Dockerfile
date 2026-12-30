# Clean Linux environment to run the smoke test of the zsh configuration.
# Nothing from the host is used except the repository, mounted read-only at /repo.
#
#   just smoke-docker
FROM alpine:3.21

# oh-my-zsh pinned to the commit the configuration was developed against.
ARG OMZ_REF=fb8eb6ccb610ea99351a3c8bb76d147f2571fd02

RUN apk add --no-cache zsh git just kubectl fzf fd perl tmux zsh-syntax-highlighting

RUN git init -q /root/.oh-my-zsh \
 && git -C /root/.oh-my-zsh fetch -q --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$OMZ_REF" \
 && git -C /root/.oh-my-zsh checkout -q FETCH_HEAD

ENV LANG=en_US.UTF-8
WORKDIR /repo
CMD ["just", "smoke"]
