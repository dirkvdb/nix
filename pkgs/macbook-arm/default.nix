{ inputs }:
let
  nativePkgs = import inputs.nixpkgs { system = "x86_64-linux"; };
  armPkgs = import inputs.nixpkgs { system = "aarch64-linux"; };
  crossPkgs = nativePkgs.pkgsCross.aarch64-multiplatform;
  inherit (nativePkgs) lib;

  localPackages = import ./local.nix {
    inherit nativePkgs armPkgs crossPkgs;
    unstableRustPlatform =
      (import inputs.nixpkgs-unstable { system = "x86_64-linux"; })
      .pkgsCross.aarch64-multiplatform.rustPlatform;
  };
  inputPackages = import ./input-apps.nix {
    inherit
      inputs
      nativePkgs
      armPkgs
      crossPkgs
      ;
  };
  crossPackages =
    (removeAttrs localPackages [ "flea-unwrapped" ])
    // inputPackages
    // {
      flea = localPackages.flea-unwrapped;
      gitcomet = import ../gitcomet/cross.nix {
        inherit (inputs) nixpkgs rust-overlay;
      };
      skwir = import ../skwir/cross.nix { inherit (inputs) skwir; };
      zed-editor = import ../zed-editor/cross.nix {
        nixpkgs = inputs.nixpkgs-unstable;
        inherit (inputs) rust-overlay;
      };
    };

  # These exact ARM derivations are already published by llm-agents. Preserve
  # their identities so they substitute upstream rather than rebuilding them.
  cachedPackages = lib.getAttrs [
    "codex"
    "copilot-cli"
    "herdr"
    "opencode2"
    "opencode2-desktop"
    "chatgpt"
  ] inputs.llm-agents.packages.aarch64-linux;
  packages = crossPackages // cachedPackages;
in
{
  inherit packages;

  # Only user-space application attributes are replaced. Kernels, firmware,
  # system components, NVF and stock nixpkgs packages remain native ARM.
  overlay =
    _final: _prev:
    localPackages
    // (removeAttrs inputPackages [ "tabulite-duckdb" ])
    // {
      inherit (crossPackages) gitcomet skwir zed-editor;
    };

  bundle = nativePkgs.linkFarm "aarch64-apps" (
    lib.mapAttrsToList (name: path: { inherit name path; }) packages
  );
}
