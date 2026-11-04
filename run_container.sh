#!/usr/bin/env bash
# Interactive shell in a container with a host folder mounted at the same path
# Run with -h for usage.
set -euo pipefail

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] IMAGE

Start IMAGE's default command (its CMD, e.g. zsh) with a host folder mounted at
the same absolute path and used as the working directory.

Options:
  -d DIR       Folder to mount (default: current directory)
  -r RCFILE    Host zshrc to use instead of the image's (mounted read-only,
               loaded via ZDOTDIR). Use a dedicated file, e.g.
               ~/.config/container.zshrc, since it gets an SELinux relabel.
  -e VAR[=VAL] Pass an environment variable. VAR alone copies the host
               value. Repeatable. Overrides the script's own defaults
               (HOME, DOCKER_CONTAINER).
  -u, --user NAME
               Run as NAME, a user that exists in the image (e.g. the
               USERNAME build arg). Default: dev, or your host username with -H
  -H, --host-user
               Run as your host user (UID:GID, HOME=/home/\$(id -un)) so files
               you create are owned by you.
  -h, --help   Show this help and exit.

Options may appear before or after IMAGE.

Examples:
  $(basename "$0") tl2025
  $(basename "$0") --user birdperson tl2025
  $(basename "$0") -H -r ~/.config/container.zshrc -e EDITOR -e TERM tl2025
  $(basename "$0") -d ~/atlas/note tl2025
EOF
  exit "${1:-0}"
}

dir="$PWD"
rcfile=""
user=""
hostuser=0
envargs=()

# Absolute path without realpath (missing on older macOS)
abspath() { (cd "$(dirname "$1")" && echo "$(pwd)/$(basename "$1")"); }

need_arg() { [[ $# -ge 2 && $2 != -* ]] || { echo "Option $1 needs an argument" >&2; usage 1; }; }

image=""
while [[ $# -gt 0 ]]; do
  case $1 in
    -d) need_arg "$@"; dir=$(cd "$2" && pwd); shift 2 ;;
    -r) need_arg "$@"; rcfile=$(abspath "$2"); shift 2 ;;
    -e) need_arg "$@"; envargs+=(-e "$2"); shift 2 ;;
    -u|--user) need_arg "$@"; user=$2; shift 2 ;;
    -H|--host-user) hostuser=1; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option $1" >&2; usage 1 ;;
    *)  [[ -z $image ]] || { echo "Only one IMAGE allowed" >&2; usage 1; }
        image=$1; shift ;;
  esac
done
[[ -n $image ]] || usage 1

[[ -d $dir ]] || { echo "Not a directory: $dir" >&2; exit 1; }

# Default user: your host username with -H, otherwise dev
if [[ -z $user ]]; then
  if (( hostuser )); then user=$(id -un); else user=dev; fi
fi

# :Z relabels the mount for SELinux so the container can read it.
args=(-it --rm -v "$dir":"$dir":Z -w "$dir")
# Defaults before user -e flags: the last -e wins, so yours override these
args+=(-e HOME="/home/$user" -e DOCKER_CONTAINER="$image")
# ${a[@]+"${a[@]}"} avoids "unbound variable" on empty arrays under set -u in bash < 4.4 (macOS).
args+=(${envargs[@]+"${envargs[@]}"})

if (( hostuser )); then
  # Host UID:GID; HOME set above since a bare UID has no passwd entry
  args+=(--user "$(id -u):$(id -g)")
else
  args+=(--user "$user")
fi

if [[ -n $rcfile ]]; then
  [[ -f $rcfile ]] || { echo "Not a file: $rcfile" >&2; exit 1; }
  # zsh has no --rcfile; it reads $ZDOTDIR/.zshrc instead of ~/.zshrc
  args+=(-v "$rcfile":/tmp/zdotdir/.zshrc:ro,Z -e ZDOTDIR=/tmp/zdotdir)
fi

exec docker run "${args[@]}" "$image"
