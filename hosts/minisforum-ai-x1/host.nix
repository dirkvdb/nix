{
  config,
  mkNixos,
  inputs,
  ...
}:
{
  flake.nixosConfigurations.mini = mkNixos {
    system = "x86_64-linux";
    features = with config.flake.modules; [
      generic.foundation
      generic.shared
      generic.user-tools
      generic.neovim
      nixos.applications
      nixos.core
      nixos.graphical
      nixos.quadlets
      nixos.services
    ];
    hostPath = ./configuration.nix;
    extraModules = [ inputs.nix-amd-ai.nixosModules.default ];
  };
}
