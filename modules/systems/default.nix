{ inputs, config, ... }:
let
  inherit (inputs)
    self
    nixpkgs
    darwin
    lanzaboote
    nix-index-database
    sops-nix
    ;
  overlay = config.flake.overlays.default;
  llmAgentsPkgs = system: inputs.llm-agents.packages.${system};
  unstablePkgsFor = system: inputs.nixpkgs-unstable.legacyPackages.${system};
  # Helper function for NixOS configurations
  mkNixos =
    {
      system,
      hostPath,
      features,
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
        { imports = features; }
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
      features,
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
        { imports = features; }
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
  _module.args = { inherit mkNixos mkDarwin; };
}
