{ inputs, ... }:
let
  inherit (inputs) nixpkgs;
  rustPlatformFor =
    {
      system,
      version,
      crossSystem ? null,
    }:
    let
      pkgs = import nixpkgs {
        inherit system;
        inherit crossSystem;
        overlays = [ inputs.rust-overlay.overlays.default ];
      };
      rustToolchain = pkgs.buildPackages.rust-bin.stable.${version}.default.override {
        targets = lib.optional (crossSystem != null) pkgs.stdenv.hostPlatform.rust.rustcTarget;
      };
      inherit (pkgs) lib;
    in
    pkgs.makeRustPlatform {
      cargo = rustToolchain;
      rustc = rustToolchain;
    };

  # GPUI uses DropGuard, stabilized in Rust 1.100.
  kiriRustPlatformFor = platform: rustPlatformFor (platform // { version = "1.100.1"; });
  macbookArmApps = import ../../pkgs/macbook-arm { inherit inputs kiriRustPlatformFor; };

  # Custom packages overlay
  overlay = final: prev: {
    plymouth-theme-nixos = prev.callPackage ../../pkgs/plymouth-theme-nixos { };
    freeimage = prev.callPackage ../../pkgs/freeimage { };
    es-de = prev.callPackage ../../pkgs/es-de { freeimage = final.freeimage; };

    make-slack-great-again = prev.callPackage ../../pkgs/make-slack-great-again { };
    hyprmoncfg = prev.callPackage ../../pkgs/hyprmoncfg { };
    siffra = prev.callPackage ../../pkgs/siffra { };
    orrery = prev.callPackage ../../pkgs/orrery { };
    oweka = prev.callPackage ../../pkgs/oweka { };
    omasend = prev.callPackage ../../pkgs/omasend { };
    localsend-cli = prev.callPackage ../../pkgs/localsend-cli { };
    lazybw = prev.callPackage ../../pkgs/lazybw { };
    all-smi = prev.callPackage ../../pkgs/all-smi { };
    gliff = prev.callPackage ../../pkgs/gliff { };
    kiri = prev.callPackage ../../pkgs/kiri {
      rustPlatform = kiriRustPlatformFor { inherit (prev.stdenv.hostPlatform) system; };
    };
    panda-reader = prev.callPackage ../../pkgs/panda-reader { };
    zed-remote-open = prev.callPackage ../../pkgs/zed-remote-open { };
    stream-tube-desktop = prev.callPackage ../../pkgs/stream-tube-desktop { };
    skwir = import ../../pkgs/skwir/media-plugins.nix {
      inherit (inputs) skwir;
      inherit (prev.stdenv.hostPlatform) system;
    } inputs.skwir.packages.${prev.stdenv.hostPlatform.system}.default;
    gitcomet =
      let
        rustPlatform = rustPlatformFor {
          inherit (prev.stdenv.hostPlatform) system;
          version = "1.100.1";
        };
      in
      prev.callPackage ../../pkgs/gitcomet {
        inherit rustPlatform;
        gitcomet = prev.gitcomet.override { inherit rustPlatform; };
      };
    zed-editor-pinned = prev.callPackage ../../pkgs/zed-editor {
      rustPlatform = rustPlatformFor {
        inherit (prev.stdenv.hostPlatform) system;
        version = "1.100.0";
      };
    };
    flea = inputs.flea.packages.${prev.stdenv.hostPlatform.system}.flea.override {
      installDesktopServices = false;
    };

    xilo-cli = inputs.xilo.packages.${prev.stdenv.hostPlatform.system}.xilo-cli;
    ai-usagebar =
      inputs.ai-usagebar.packages.${prev.stdenv.hostPlatform.system}.default.overrideAttrs
        (old: {
          # Nixpkgs' Cargo setup selects system SQLite over the bundled copy.
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.pkg-config ];
          buildInputs = (old.buildInputs or [ ]) ++ [ prev.sqlite ];
        });
    ram = inputs.ram.packages.${prev.stdenv.hostPlatform.system}.ram;
    map = import ../../pkgs/map.nix {
      inherit inputs;
      pkgs = prev;
    };
    tabulite = inputs.tabulite.packages.${prev.stdenv.hostPlatform.system}.default;
    topq = inputs.topq.packages.${prev.stdenv.hostPlatform.system}.default;

    # Do not publish Secret Service until the startup database is unlocked, so early
    # clients cannot turn the normal key-file load into an interactive unlock prompt.
    keepassxc = prev.keepassxc.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        ./apps/keepassxc/FdoSecretsDeferUntilUnlocked.patch
      ];
    });
  };
in
{
  _module.args.macbookArmApps = macbookArmApps;
  flake = {
    overlays.default = overlay;

    packages =
      nixpkgs.lib.genAttrs
        [
          "x86_64-linux"
          "aarch64-linux"
          "aarch64-darwin"
        ]
        (
          system:
          let
            pkgs = import nixpkgs {
              inherit system;
              overlays = [ overlay ];
            };
          in
          {
            inherit (pkgs) all-smi;
          }
          // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            inherit (pkgs) kiri skwir stream-tube-desktop;
          }
          // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") (
            nixpkgs.lib.mapAttrs' (
              name: package: nixpkgs.lib.nameValuePair "${name}-aarch64" package
            ) macbookArmApps.packages
            // {
              aarch64-apps = macbookArmApps.bundle;
            }
          )
        );
  };
}
