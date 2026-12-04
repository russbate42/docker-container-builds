# syntax=docker/dockerfile:1
# Build from the repo root (the shared setup script lives there):
#   docker build -f TumbleweedAIToolkit/Dockerfile -t ai-toolkit:tw .
FROM opensuse/tumbleweed

ARG USERNAME=dev
ENV LANG=C.UTF-8

# Tumbleweed is rolling, so distro Go/Node/Neovim are already current.
RUN zypper -n refresh && zypper -n install --no-recommends \
      sudo shadow git curl wget tar gzip xz unzip which ca-certificates \
      glibc-locale libatomic1 findutils \
      gcc gcc-c++ make cmake pkgconf-pkg-config libopenssl-devel \
      python3 python3-pip \
      go nodejs-default npm-default \
      tmux kitty zsh neovim vim nano stow \
      ripgrep fd fzf bat eza zoxide jq lazygit gh htop btop \
    && zypper clean -a

# npm-distributed agents (global, as root). Install only: nothing here runs
# `openclaw onboard` or its daemon; do that yourself if you want it.
# Retries and low parallelism help on flaky networks. Each install is its own
# layer so a failure doesn't redo the rest; each cleans its npm cache so the
# layers stay small.
RUN npm config set fetch-retries 5 \
 && npm config set fetch-retry-maxtimeout 120000 \
 && npm config set maxsockets 4
RUN npm install -g @google/gemini-cli && npm cache clean --force
RUN npm install -g @charmland/crush && npm cache clean --force
RUN SHARP_IGNORE_GLOBAL_LIBVIPS=1 npm install -g openclaw@latest && npm cache clean --force
RUN npm install -g @openai/codex && npm cache clean --force
RUN npm install -g opencode-ai && npm cache clean --force

RUN useradd -m -s /bin/zsh ${USERNAME} \
    && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
    && chmod 0440 /etc/sudoers.d/${USERNAME}

USER ${USERNAME}
WORKDIR /home/${USERNAME}
ENV PATH=/home/${USERNAME}/.local/bin:/home/${USERNAME}/.cargo/bin:/home/${USERNAME}/go/bin:${PATH}

COPY --chown=${USERNAME} ai-toolkit-setup.sh /home/${USERNAME}/
RUN bash /home/${USERNAME}/ai-toolkit-setup.sh

# Dotfiles last: the installers above write their own .bashrc/.zshrc edits
# (rustup, oh-my-zsh's template, ...); manage.sh moves those to *.bak and
# symlinks yours in their place.
RUN git clone https://github.com/russbate42/light-dotfiles
RUN ./light-dotfiles/manage.sh link

CMD ["zsh", "-l"]
