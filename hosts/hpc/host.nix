{ inputs, config, ... }:
let
  inherit (inputs) nixpkgs;
  inherit (config.flake) modules;
  overlay = config.flake.overlays.default;
  llmAgentsPkgs = system: inputs.llm-agents.packages.${system};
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
in
{
  flake.homeConfigurations.hpc = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = hpcPkgs;
    modules = [
      ./home.nix
      modules.generic.foundation
      modules.generic.user-tools
      modules.homeManager.git
    ];
    extraSpecialArgs = {
      inherit inputs;
      system = hpcSystem;
      mkHome = _: attrs: attrs;
      llmAgentsPkgs = llmAgentsPkgs hpcSystem;
    };
  };
}
