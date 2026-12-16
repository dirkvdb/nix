{
  description = "nix system flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    xilo = {
      url = "github:stubbedev/xilo/v2.0.5";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    ram = {
      url = "github:dirkvdb/ram";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Map's static package overlay needs the Nixpkgs revision pinned by pkgs-mod.
    map = {
      url = "git+https://github.com/dirkvdb/map.git?ref=main";
      # Match Map's infra-rs submodule so the source agrees with Cargo.lock.
      inputs.infra-rs = {
        url = "github:VITObelgium/infra-rs/e9d8c6600fde568816aa0f12f540a9bea116a7f1";
        flake = false;
      };
    };

    tabulite = {
      url = "github:dirkvdb/tabulite";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    topq = {
      url = "github:dirkvdb/topq";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ai-usagebar = {
      url = "github:akitaonrails/ai-usagebar/v1.59.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # prebuilt database for nix-index (find packages for missing binaries)
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    obsidian-extensions = {
      url = "github:karaolidis/nix-obsidian-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.home-manager.follows = "home-manager";
    };

    apple-silicon = {
      url = "github:nix-community/nixos-apple-silicon/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:NotAShelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixflix.url = "github:kiriwalawren/nixflix/v6.1.0";

    vpn-jumphost = {
      url = "github:VITO-RMA/vpn-jumphost";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-amd-ai = {
      url = "github:noamsto/nix-amd-ai";
      # inputs.nixpkgs.follows = "nixpkgs";
    };

    silent-sddm = {
      url = "github:uiriansan/SilentSDDM";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent.url = "github:NousResearch/hermes-agent/v1.0.5";

    skwir = {
      url = "github:skwir-org/skwir/v0.9.3";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-index-database,
      sops-nix,
      darwin,
      lanzaboote,
      ...
    }@inputs:
    let

      rustPlatformFor =
        system: version:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ inputs.rust-overlay.overlays.default ];
          };
          rustToolchain = pkgs.rust-bin.stable.${version}.default;
        in
        pkgs.makeRustPlatform {
          cargo = rustToolchain;
          rustc = rustToolchain;
        };

      llmAgentsPkgs = system: inputs.llm-agents.packages.${system};
      unstablePkgsFor = system: inputs.nixpkgs-unstable.legacyPackages.${system};
      macbookArmApps = import ./pkgs/macbook-arm { inherit inputs; };

      # Custom packages overlay
      overlay = final: prev: {
        plymouth-theme-nixos = prev.callPackage ./pkgs/plymouth-theme-nixos { };
        freeimage = prev.callPackage ./pkgs/freeimage { };
        es-de = prev.callPackage ./pkgs/es-de { freeimage = final.freeimage; };

        make-slack-great-again = prev.callPackage ./pkgs/make-slack-great-again { };
        hyprmoncfg = prev.callPackage ./pkgs/hyprmoncfg { };
        siffra = prev.callPackage ./pkgs/siffra { };
        orrery = prev.callPackage ./pkgs/orrery { };
        oweka = prev.callPackage ./pkgs/oweka { };
        omasend = prev.callPackage ./pkgs/omasend { };
        localsend-cli = prev.callPackage ./pkgs/localsend-cli { };
        lazybw = prev.callPackage ./pkgs/lazybw { };
        all-smi = prev.callPackage ./pkgs/all-smi { };
        gliff = prev.callPackage ./pkgs/gliff { };
        panda-reader = prev.callPackage ./pkgs/panda-reader { };
        zed-remote-open = prev.callPackage ./pkgs/zed-remote-open { };
        stream-tube-desktop = prev.callPackage ./pkgs/stream-tube-desktop { };
        skwir = import ./pkgs/skwir/media-plugins.nix {
          inherit (inputs) skwir;
          inherit (prev.stdenv.hostPlatform) system;
        } inputs.skwir.packages.${prev.stdenv.hostPlatform.system}.default;
        gitcomet =
          let
            rustPlatform = rustPlatformFor prev.stdenv.hostPlatform.system "1.100.0";
          in
          prev.callPackage ./pkgs/gitcomet {
            inherit rustPlatform;
            gitcomet = prev.gitcomet.override { inherit rustPlatform; };
          };
        zed-editor-pinned = prev.callPackage ./pkgs/zed-editor {
          rustPlatform = rustPlatformFor prev.stdenv.hostPlatform.system "1.100.0";
        };
        flea-unwrapped = prev.callPackage ./pkgs/flea {
          localsend-cli = final.localsend-cli;
          rustPlatform = rustPlatformFor prev.stdenv.hostPlatform.system "1.100.1";
        };
        flea = prev.callPackage ./pkgs/flea/fhs.nix {
          inherit (final) flea-unwrapped;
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
        map = inputs.map.packages.${prev.stdenv.hostPlatform.system}.default;
        tabulite = inputs.tabulite.packages.${prev.stdenv.hostPlatform.system}.default;
        topq = inputs.topq.packages.${prev.stdenv.hostPlatform.system}.default;

        # Pin Sublime Merge to Build 2136
        sublime-merge = prev.callPackage (import
          "${inputs.nixpkgs}/pkgs/applications/version-management/sublime-merge/common.nix"
          {
            buildVersion = "2136";
            aarch64sha256 = "sha256-YtEnzifgq/eQWtrTtp7A/7N8W1bLQsYr82islf1IoqM=";
            x64sha256 = "sha256-gwnbtxd2gphEzgYZzWcx/EYNnmhW5O0orEcgWZRgTE0=";
          }
        ) { };

        # Do not publish Secret Service until the startup database is unlocked, so early
        # clients cannot turn the normal key-file load into an interactive unlock prompt.
        keepassxc = prev.keepassxc.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [
            ./modules/home/apps/keepassxc/FdoSecretsDeferUntilUnlocked.patch
          ];
        });
      };

      hpcSystem = "x86_64-linux";
      hpcOverlay = final: prev: {
        yazi = prev.yazi-unwrapped;
      };
      hpcPkgs = import nixpkgs {
        system = hpcSystem;
        overlays = [
          overlay
          hpcOverlay
        ];
        config.allowUnfree = true;
      };

      # Helper function for NixOS configurations
      mkNixos =
        {
          system,
          hostPath,
          extraModules ? [ ],
          extraOverlays ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs system self;
            llmAgentsPkgs = llmAgentsPkgs system;
            unstablePkgs = unstablePkgsFor system;
            mkHome = userName: attrs: { home-manager.users.${userName} = attrs; };
          };
          modules = [
            hostPath
            lanzaboote.nixosModules.lanzaboote
            nix-index-database.nixosModules.nix-index
            sops-nix.nixosModules.sops
            inputs.nixflix.nixosModules.default
            inputs.silent-sddm.nixosModules.default
            {
              nixpkgs.hostPlatform = system;
            }
            {
              nixpkgs.overlays = [
                overlay
                inputs.obsidian-extensions.overlays.default
                inputs.vpn-jumphost.overlays.default
              ]
              ++ extraOverlays;
            }
          ]
          ++ extraModules;
        };

      # Helper function for Darwin configurations
      mkDarwin =
        {
          system,
          hostPath,
          extraOverlays ? [ ],
        }:
        darwin.lib.darwinSystem {
          specialArgs = {
            inherit inputs system;
            llmAgentsPkgs = llmAgentsPkgs system;
            unstablePkgs = unstablePkgsFor system;
            mkHome = userName: attrs: { home-manager.users.${userName} = attrs; };
          };
          modules = [
            hostPath
            nix-index-database.darwinModules.nix-index
            {
              nixpkgs.overlays = [
                overlay
                inputs.obsidian-extensions.overlays.default
              ]
              ++ extraOverlays;
            }
          ];
        };
    in
    {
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
              inherit (pkgs) skwir stream-tube-desktop;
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

      nixosConfigurations = {
        mini = mkNixos {
          system = "x86_64-linux";
          hostPath = ./hosts/minisforum-ai-x1/configuration.nix;
          extraModules = [ inputs.nix-amd-ai.nixosModules.default ];
        };

        macbook-pro = mkNixos {
          system = "aarch64-linux";
          hostPath = ./hosts/macbook-pro-m2-nixos/configuration.nix;
          extraModules = [ inputs.apple-silicon.nixosModules.apple-silicon-support ];
          extraOverlays = [
            inputs.apple-silicon.overlays.apple-silicon-overlay
            macbookArmApps.overlay
          ];
        };

        wsl = mkNixos {
          system = "x86_64-linux";
          hostPath = ./hosts/wsl/configuration.nix;
          extraModules = [ inputs.nixos-wsl.nixosModules.default ];
        };

        mediastation = mkNixos {
          system = "x86_64-linux";
          hostPath = ./hosts/mediastation/configuration.nix;
        };
        macmini = mkNixos {
          system = "x86_64-linux";
          hostPath = ./hosts/macmini/configuration.nix;
        };

        dell-workstation = mkNixos {
          system = "x86_64-linux";
          hostPath = ./hosts/dell-workstation/configuration.nix;
        };

        # Installer ISO
        installer = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit self; };
          modules = [
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-graphical-gnome.nix"
            ./hosts/installer/configuration.nix
            { nixpkgs.hostPlatform = "x86_64-linux"; }
          ];
        };
      };

      darwinConfigurations."macbook-pro-osx" = mkDarwin {
        system = "aarch64-darwin";
        hostPath = ./hosts/macbook-pro-m2/configuration.nix;
      };

      homeConfigurations = {
        hpc = inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = hpcPkgs;
          modules = [ ./hosts/hpc/home.nix ];
          extraSpecialArgs = {
            inherit inputs;
            system = hpcSystem;
            mkHome = _: attrs: attrs;
            llmAgentsPkgs = llmAgentsPkgs hpcSystem;
          };
        };
      };
    };
}
