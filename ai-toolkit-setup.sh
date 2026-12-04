#!/usr/bin/env bash
# Per-user installs, shared by both Dockerfiles. Runs as the non-root user,
# because these installers all put things under $HOME.
set -euo pipefail
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/go/bin:/usr/local/go/bin:$PATH"

# Rust (rustup, stable toolchain)
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile default

# uv (Python tooling; Hermes uses it too)
curl -LsSf https://astral.sh/uv/install.sh | sh

# Claude Code (native installer -> ~/.local/bin/claude)
curl -fsSL https://claude.ai/install.sh | bash
# Skip first-run onboarding so CLAUDE_CODE_OAUTH_TOKEN works interactively
[ -s ~/.claude.json ] || echo '{}' > ~/.claude.json
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["hasCompletedOnboarding"]=True;json.dump(d,open(p,"w"))' ~/.claude.json

# Hermes Agent (Nous Research). --non-interactive skips both the `hermes setup`
# wizard and the gateway service install; run `hermes setup` yourself if wanted.
curl -fsSL https://raw.githubusercontent.com/NousResearch/hermes-agent/main/scripts/install.sh \
  | bash -s -- --non-interactive

# Herdr (agent-aware terminal multiplexer)
curl -fsSL https://herdr.dev/install.sh | sh

# Fill gaps the distro didn't cover (Ubuntu 24.04 has no lazygit package)
command -v lazygit >/dev/null || go install github.com/jesseduffield/lazygit@latest

# oh-my-zsh: --unattended = don't chsh, don't launch zsh. Your dotfiles'
# .zshrc replaces its template later; that .zshrc decides whether it loads.
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" \
  "" --unattended
