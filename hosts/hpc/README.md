# Devenv on HPC with nix-rootless

If the project already exposes the shell you need in `flake.nix`, use the
active nix-rootless CLI: `nix develop`. If that shell uses
[devenv's flake integration](https://devenv.sh/guides/using-with-flakes/), it
may need `nix develop --no-pure-eval` to discover the working directory.

Otherwise, use the HPC launcher. With
[nix-rootless v0.2.0](https://tangled.org/superkenvery.tngl.sh/nix-rootless/tags/v0.2.0)
installed and active, run `devup` in Fish from the directory containing
`devenv.nix`. In other shells, run `sh "$HOME/nix/hosts/hpc/devenv.sh"`.

The launcher runs `nix develop` against a separate flake in `hosts/hpc`. It
imports your existing `devenv.nix`. Inputs from `devenv.lock` take precedence
over inputs from a project flake; the HPC launcher's pins provide defaults.
If `devenv.lock` pins Cachix's patched Nixpkgs, the shell uses the corresponding
upstream Nixpkgs revision without building `devenv-nixpkgs-patched` on the cluster.
It does not create or edit project configuration files. Devenv's state goes
under `${XDG_STATE_HOME:-$HOME/.local/state}/hpc-devenv`. Project hooks still
run normally and can write files of their own.

This is a replacement for `devenv shell`, not the standalone CLI. It does not
read `devenv.yaml` or create lock files. Inputs declared only in `devenv.yaml`
must already be resolved in `devenv.lock`. Only run it for projects you trust.
Evaluation is impure so it can read the working tree, and the launcher accepts
the adapter flake's signed devenv Cachix cache.

Uncached dependencies still need to build. To avoid unpacking source trees on
the home filesystem, `devup` uses `$SLURM_TMPDIR` when it is an absolute,
writable directory, and `/tmp` otherwise. If the directory has the setgid bit,
the launcher creates a private subdirectory without it: inherited setgid bits
can make Nix's syscall filter reject `chmod` during unpacking. The rootless
store stays in place. For large builds, run on a compute node with enough
scratch space. To choose another scratch location, set `SLURM_TMPDIR` before
running `devup`.
