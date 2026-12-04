# syntax=docker/dockerfile:1
# Build from the repo root (the shared setup script lives there):
#   docker build -f UbuntuAIToolkit/Dockerfile --build-arg USER_UID=$(id -u) --build-arg USER_GID=$(id -g) \
#     -t ai-toolkit:ubuntu .
FROM ubuntu:24.04

ARG USERNAME=dev
# Match your host user so files written to bind mounts are owned by you:
#   --build-arg USER_UID=$(id -u) --build-arg USER_GID=$(id -g)
ARG USER_UID=1000
ARG USER_GID=1000
ARG NODE_MAJOR=24
ARG DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
      sudo git curl wget ca-certificates gnupg tar xz-utils unzip \
      locales libatomic1 findutils \
      build-essential cmake pkg-config libssl-dev \
      python3 python3-pip python3-venv \
      tmux kitty kitty-terminfo zsh vim nano stow \
      ripgrep fd-find fzf bat eza zoxide jq gh htop btop \
    && locale-gen en_US.UTF-8 \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && ln -s /usr/bin/batcat /usr/local/bin/bat \
    && rm -rf /var/lib/apt/lists/*

# Apt's Node (18) is too old for OpenClaw (needs 22+) -> NodeSource
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR}.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

# Apt's Go and Neovim lag well behind -> upstream tarballs (matches Tumbleweed)
RUN GOVER=$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1) \
    && curl -fsSL "https://go.dev/dl/${GOVER}.linux-$(dpkg --print-architecture).tar.gz" \
       | tar -C /usr/local -xz
RUN ARCH=$(uname -m | sed 's/aarch64/arm64/') \
    && curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${ARCH}.tar.gz" \
       | tar -C /opt -xz \
    && ln -s /opt/nvim-linux-${ARCH}/bin/nvim /usr/local/bin/nvim
ENV PATH=/usr/local/go/bin:${PATH}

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

RUN userdel -r ubuntu 2>/dev/null || true \
    && (getent group ${USER_GID} >/dev/null || groupadd -g ${USER_GID} ${USERNAME}) \
    && useradd -m -u ${USER_UID} -g ${USER_GID} -s /bin/zsh ${USERNAME} \
    && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
    && chmod 0440 /etc/sudoers.d/${USERNAME}

USER ${USERNAME}
WORKDIR /home/${USERNAME}
ENV PATH=/home/${USERNAME}/.local/bin:/home/${USERNAME}/.cargo/bin:/home/${USERNAME}/go/bin:${PATH}

COPY --chown=${USERNAME} ai-toolkit-setup.sh /tmp/setup.sh
RUN bash /tmp/setup.sh && rm /tmp/setup.sh

# Dotfiles last: the installers above write their own .bashrc/.zshrc edits
# (rustup, oh-my-zsh's template, ...); manage.sh moves those to *.bak and
# symlinks yours in their place.
RUN git clone https://github.com/russbate42/light-dotfiles
RUN ./light-dotfiles/manage.sh link

CMD ["zsh", "-l"]
