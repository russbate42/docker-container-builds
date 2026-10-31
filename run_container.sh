#!/usr/bin/env bash
# Interactive bash session in a container with a host folder mounted at /work.
# Run with -h for usage.
set -euo pipefail

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] IMAGE

Start an interactive bash session in IMAGE with a host folder mounted at /work.

Options:
  -d DIR       Folder to mount at /work (default: current directory)
  -r RCFILE    Host bashrc to load in the container (mounted read-only).
               Use a dedicated file, e.g. ~/.config/container.bashrc,
               since it gets an SELinux relabel.
  -e VAR[=VAL] Pass an environment variable. VAR alone copies the host
               value. Repeatable.
  -u           Run as your host user so files you create are owned by you
               (sets HOME=/tmp inside the container).
  -h, --help   Show this help and exit.

Options may appear before or after IMAGE.

Examples:
  $(basename "$0") ubuntu:24.04
  $(basename "$0") -u tl2025
  $(basename "$0") -u -r ~/.config/container.bashrc -e EDITOR -e TERM tl2025
  $(basename "$0") -d ~/atlas/note -u tl2025
EOF
  exit "${1:-0}"
}

dir="$PWD"
rcfile=""
asuser=0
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
    -u) asuser=1; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option $1" >&2; usage 1 ;;
    *)  [[ -z $image ]] || { echo "Only one IMAGE allowed" >&2; usage 1; }
        image=$1; shift ;;
  esac
done
[[ -n $image ]] || usage 1

[[ -d $dir ]] || { echo "Not a directory: $dir" >&2; exit 1; }

# :Z relabels the mount for SELinux so the container can read it
args=(-it --rm -v "$dir":/work:Z -w /work "${envargs[@]}")

if (( asuser )); then
  # No passwd entry for your UID in the container, so give it a writable HOME
  args+=(--user "$(id -u):$(id -g)" -e HOME=/tmp)
fi

cmd=()
if [[ -n $rcfile ]]; then
  [[ -f $rcfile ]] || { echo "Not a file: $rcfile" >&2; exit 1; }
  args+=(-v "$rcfile":/tmp/host.bashrc:ro,Z)
  cmd=(bash --rcfile /tmp/host.bashrc)
fi

exec docker run "${args[@]}" "$image" "${cmd[@]}"
