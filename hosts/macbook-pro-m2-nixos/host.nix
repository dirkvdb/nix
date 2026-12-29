{
  config,
  mkNixos,
  inputs,
  macbookArmApps,
  ...
}:
{
  flake.nixosConfigurations.macbook-pro = mkNixos {
    system = "aarch64-linux";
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
    extraModules = [ inputs.aurora.nixosModules.hardware ];
    extraOverlays = [ macbookArmApps.overlay ];
  };
}
