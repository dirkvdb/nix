{
  config,
  mkNixos,
  inputs,
  ...
}:
{
  flake.nixosConfigurations.wsl = mkNixos {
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
    extraModules = [ inputs.nixos-wsl.nixosModules.default ];
  };
}
