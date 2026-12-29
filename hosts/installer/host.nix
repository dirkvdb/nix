{ inputs, ... }:
let
  inherit (inputs) self nixpkgs;
in
{
  flake.nixosConfigurations.installer = nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = { inherit self; };
    modules = [
      "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-graphical-gnome.nix"
      ./configuration.nix
      { nixpkgs.hostPlatform = "x86_64-linux"; }
    ];
  };
}
