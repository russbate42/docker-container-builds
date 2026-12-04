#!/usr/bin/env bash
# Interactive shell in a hardened container, with a host folder mounted at the
# same absolute path. Before starting, checks what you're about to hand the
# agent (folder, rcfile, env vars, secrets file) and asks if anything looks
# risky. Run with -h for usage; SECURITY.md explains each check.
set -euo pipefail

# ----------------------------------------------------------------------------
# Output helpers. Everything goes to stderr so --dry-run's stdout is only the
# command. Colors are off when stderr isn't a terminal or NO_COLOR is set.
# ----------------------------------------------------------------------------
if [[ -t 2 && -z ${NO_COLOR:-} ]]; then
  BOLD=$'\033[1m'; RED=$'\033[91m'; ORG=$'\033[38;5;208m'; YEL=$'\033[93m'
  GRN=$'\033[38;5;35m'; BLU=$'\033[94m'; PRP=$'\033[38;5;135m'; RST=$'\033[0m'
else
  BOLD=""; RED=""; ORG=""; YEL=""; GRN=""; BLU=""; PRP=""; RST=""
fi
TICK="${GRN}${BOLD}✔${RST}"
CROSS="${RED}${BOLD}✘${RST}"

dangers=0   # problems serious enough to ask before starting
clean=1     # reset by step(); warn/danger clear it

say()    { printf -- '%s\n' "$*" >&2; }
step()   { say ""; say "--> $*"; clean=1; }
ok()     { say "    +-> ${TICK} $*"; }
note()   { say "    +-> ${YEL}${BOLD}INFO:${RST} $*"; }
warn()   { say "    +-> ${ORG}${BOLD}WARNING:${RST}${ORG} $*${RST}"; clean=0; }
danger() { say "    +-> ${RED}${BOLD}DANGER:${RST}${RED} $*${RST}"; clean=0; dangers=$((dangers + 1)); }
detail() { say "          $*"; }
die()    { say ""; say "${CROSS} $*"; say ""; exit 1; }

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] IMAGE

Start IMAGE's default command (its CMD, e.g. zsh) as a non-root user, with a
host folder mounted at the same absolute path and used as the working
directory. Before starting, checks the folder, rcfile, -e variables and secrets
file for things an agent shouldn't see, and asks before continuing if it finds
something serious. See SECURITY.md.

Options:
  -d DIR       Folder to mount (default: current directory). The agent can
               read, change and delete everything in it.
  -s FILE      Secrets file (API keys, git tokens), passed with --env-file.
               Default: ~/.config/agent-box/secrets.env if it exists.
               "-s none" passes no secrets.
  -p, --persist NAME
               Keep the container's home directory in the named volume NAME,
               so logins, shell history and tool config survive restarts.
               Default: none; home is wiped when the container exits.
  -r RCFILE    Host zshrc to use instead of the image's (mounted read-only,
               loaded via ZDOTDIR). The agent can read it. Use a dedicated
               file, e.g. ~/.config/container.zshrc, since it gets an SELinux
               relabel.
  -e VAR[=VAL] Pass an environment variable. VAR alone copies the host
               value. Repeatable. Overrides the script's own defaults
               (HOME, DOCKER_CONTAINER). Secrets belong in -s, not here.
  -u, --user NAME
               Run as NAME, a user that exists in the image (e.g. the
               USERNAME build arg). Default: dev, or your host username with -H
  -H, --host-user
               Run as your host user (UID:GID, HOME=/home/\$(id -un)) so files
               you create are owned by you.
  -y, --yes    Don't ask before starting when a check finds a problem.
  -n, --dry-run
               Run the checks and print the container command, then exit.
  -h, --help   Show this help and exit.

Options may appear before or after IMAGE.

Environment:
  CONTAINER_ENGINE  Command to use instead of docker (e.g. podman).
  NO_COLOR          Set to disable colored output.

Examples:
  $(basename "$0") tl2025
  $(basename "$0") -d ~/agent-work/myrepo -p myrepo-home tl2025
  $(basename "$0") --user birdperson tl2025
  $(basename "$0") -H -r ~/.config/container.zshrc -e EDITOR -e TERM tl2025
  $(basename "$0") -n -d ~/agent-work/myrepo tl2025
EOF
  exit "${1:-0}"
}

# ----------------------------------------------------------------------------
# Arguments
# ----------------------------------------------------------------------------
dir="$PWD"
rcfile=""
user=""
hostuser=0
secrets=""
persist=""
yes=0
dryrun=0
envspecs=()
image=""
engine=${CONTAINER_ENGINE:-docker}
default_secrets="${XDG_CONFIG_HOME:-$HOME/.config}/agent-box/secrets.env"

# Absolute, symlink-free path without realpath (missing on older macOS)
abspath() { (cd "$(dirname "$1")" && echo "$(pwd -P)/$(basename "$1")"); }

need_arg() { [[ $# -ge 2 && $2 != -* ]] || { echo "Option $1 needs an argument" >&2; usage 1; }; }

while [[ $# -gt 0 ]]; do
  case $1 in
    -d) need_arg "$@"; dir=$(cd "$2" && pwd); shift 2 ;;
    -s) need_arg "$@"; secrets=$2; shift 2 ;;
    -p|--persist) need_arg "$@"; persist=$2; shift 2 ;;
    -r) need_arg "$@"; rcfile=$(abspath "$2"); shift 2 ;;
    -e) need_arg "$@"; envspecs+=("$2"); shift 2 ;;
    -u|--user) need_arg "$@"; user=$2; shift 2 ;;
    -H|--host-user) hostuser=1; shift ;;
    -y|--yes) yes=1; shift ;;
    -n|--dry-run) dryrun=1; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option $1" >&2; usage 1 ;;
    *)  [[ -z $image ]] || { echo "Only one IMAGE allowed" >&2; usage 1; }
        image=$1; shift ;;
  esac
done
[[ -n $image ]] || usage 1
[[ -d $dir ]] || die "Not a directory: $dir"

if (( ! dryrun )) && ! command -v "$engine" >/dev/null 2>&1; then
  die "'$engine' not found. Install Docker, or set CONTAINER_ENGINE (e.g. podman)."
fi

# A volume name with a slash is treated as a bind mount by docker, so
# "-p ~/" would silently mount your home directory. Only accept plain names.
if [[ -n $persist && ! $persist =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
  die "--persist takes a volume NAME (letters, digits, _ . -), not a path: $persist"
fi

secrets_off=0
if [[ $secrets == none ]]; then
  secrets=""; secrets_off=1
elif [[ -n $secrets ]]; then
  [[ -f $secrets ]] || die "Secrets file not found: $secrets"
  secrets=$(abspath "$secrets")
elif [[ -f $default_secrets ]]; then
  secrets=$(abspath "$default_secrets")
fi

# Default user: your host username with -H, otherwise dev
if [[ -z $user ]]; then
  if (( hostuser )); then user=$(id -un); else user=dev; fi
fi

# Physical paths for comparisons, so symlinks can't hide that a folder is $HOME
dir_p=$(cd "$dir" && pwd -P)
home_p=$(cd "$HOME" && pwd -P)

confirm() {
  if (( yes )); then
    warn "--yes given, continuing anyway."
    return 0
  fi
  [[ -t 0 ]] || die "Not a terminal, so I can't ask. Fix the above or re-run with --yes."
  local yn
  while true; do
    printf '%s' "Start the container anyway? (y/n): " >&2
    read -r yn
    case $yn in
      [Yy]*) return 0 ;;
      [Nn]*) say "Aborted."; exit 1 ;;
      *) say "Please answer y or n." ;;
    esac
  done
}

# ----------------------------------------------------------------------------
# Checks
# ----------------------------------------------------------------------------
source check_functions.sh

say ""
say "${PRP}${BOLD}Agent container pre-flight${RST}"

check_mount
if [[ -n $rcfile ]]; then check_rcfile; fi
if [[ -n ${envspecs[*]+set} ]]; then check_env; fi
if [[ -n $secrets ]]; then
  check_secrets
elif (( secrets_off )); then
  step "Secrets file"
  note "-s none: no secrets passed."
else
  step "Secrets file"
  note "none at $default_secrets. Agents will ask you to log in or paste a key."
  detail "Set one up: ${BLU}mkdir -p \"$(dirname "$default_secrets")\" && cp secrets.env.example \"$default_secrets\" && chmod 600 \"$default_secrets\"${RST}"
fi

if (( dangers > 0 )); then
  say ""
  say "${RED}${BOLD}${dangers} serious problem(s) above.${RST} An agent in this container could read or leak what was flagged."
  confirm
fi

# ----------------------------------------------------------------------------
# Build the command
# ----------------------------------------------------------------------------
# :Z relabels the mount for SELinux so the container can read it.
args=(-it --rm -v "$dir":"$dir":Z -w "$dir")
# Hardening: no Linux capabilities, no setuid escalation (so no sudo), and a
# cap on process count to stop runaway forks.
args+=(--cap-drop=ALL --security-opt=no-new-privileges --pids-limit=4096)
# Defaults before user -e flags: the last -e wins, so yours override these
args+=(-e HOME="/home/$user" -e DOCKER_CONTAINER="$image")
if [[ -n $secrets ]]; then
  args+=(--env-file "$secrets")
fi
# ${a[@]+"${a[@]}"} avoids "unbound variable" on empty arrays under set -u in bash < 4.4 (macOS).
for spec in ${envspecs[@]+"${envspecs[@]}"}; do
  args+=(-e "$spec")
done
if [[ -n $persist ]]; then
  args+=(-v "$persist":"/home/$user")
fi

if (( hostuser )); then
  # Host UID:GID; HOME set above since a bare UID has no passwd entry
  args+=(--user "$(id -u):$(id -g)")
else
  args+=(--user "$user")
fi

if [[ -n $rcfile ]]; then
  # zsh has no --rcfile; it reads $ZDOTDIR/.zshrc instead of ~/.zshrc
  # shellcheck disable=SC2054  # the comma is in the mount options, not an array separator
  args+=(-v "$rcfile":/tmp/zdotdir/.zshrc:ro,Z -e ZDOTDIR=/tmp/zdotdir)
fi

# ----------------------------------------------------------------------------
# Summary and launch
# ----------------------------------------------------------------------------
row() { say "    $(printf '%-8s' "$1") $2"; }

step "Starting ${BOLD}${image}${RST} with ${engine}"
if (( hostuser )); then
  row user "$user (host UID:GID $(id -u):$(id -g))"
else
  row user "$user"
fi
row mount "$dir (read-write)"
if [[ -n $persist ]]; then
  row home "volume '$persist' (kept between runs)"
else
  row home "temporary (wiped on exit)"
fi
row secrets "${secrets:-none}"
if [[ -n $rcfile ]]; then
  row rcfile "$rcfile (read-only)"
else
  row rcfile "image default"
fi
row limits "no capabilities, no privilege escalation (sudo won't work), max 4096 processes"
say ""

if (( dryrun )); then
  say "--> ${YEL}Dry run${RST}, not starting. Command:"
  printf '%q ' "$engine" run "${args[@]}" "$image"
  printf '\n'
  exit 0
fi

exec "${engine}" run "${args[@]}" "${image}"
