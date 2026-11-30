#!/bin/sh
set -eu

launcher_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
project=$(pwd -P)

if [ ! -f "$project/devenv.nix" ]; then
    echo 'Run this from the project directory containing devenv.nix.' >&2
    exit 1
fi
if [ "${NIX_ROOTLESS:-}" != 1 ] || [ ! -x "${NIX_ROOTLESS_HOME:-}/bin/nix" ]; then
    echo 'Activate your nix-rootless installation before running this launcher.' >&2
    exit 1
fi

export HPC_DEVENV_PROJECT="$project"
export HPC_DEVENV_STATE="${XDG_STATE_HOME:-$HOME/.local/state}"

# Keep temporary build trees off the home filesystem, where unpacking can fail on chmod.
build_dir=/tmp
case ${SLURM_TMPDIR:-} in
    /*)
        if [ -d "$SLURM_TMPDIR" ] && [ -w "$SLURM_TMPDIR" ] && [ -x "$SLURM_TMPDIR" ]; then
            build_dir=$SLURM_TMPDIR
        fi
        ;;
esac

# Nix's syscall filter rejects chmod calls that preserve an inherited setgid bit.
private_build_dir=
if [ -g "$build_dir" ]; then
    private_build_dir=$(mktemp -d "$build_dir/devup.XXXXXXXX")
    trap 'rmdir -- "$private_build_dir" 2>/dev/null || :' EXIT
    chmod g-s "$private_build_dir"
    build_dir=$private_build_dir
fi

# Rootless builds do not use the sandbox. Avoid treating a relocated default
# sandbox path (such as the short BusyBox alias) as a logical store path.
set -- "$NIX_ROOTLESS_HOME/bin/nix" --extra-experimental-features 'nix-command flakes' develop \
    --no-pure-eval --accept-flake-config --no-update-lock-file --option sandbox-paths '' \
    --option build-dir "$build_dir" "path:$launcher_dir" "$@"
if [ -n "$private_build_dir" ]; then
    "$@"
else
    exec "$@"
fi
