{ config, ... }:
let
  gitTools = config.flake.modules.homeManager.git;
in
{
  flake.modules.darwin.home-manager =
    {
      lib,
      config,
      inputs,
      system,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.user.home-manager;
    in
    {
      imports = [
        inputs.home-manager.darwinModules.home-manager
      ];

      config = lib.mkIf cfg.enable {
        home-manager = {
          useUserPackages = true;
          useGlobalPkgs = true;
          extraSpecialArgs = {
            inherit
              inputs
              system
              user
              ;
          };
          sharedModules = [
            gitTools
            inputs.zen-browser.homeModules.default
            inputs.nvf.homeModules.default
          ];
          users.${user.name}.imports = [ ./_helpers/darwin/home.nix ];
        };
      };
    };

  flake.modules.nixos.home-manager =
    {
      lib,
      config,
      inputs,
      system,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.user.home-manager;
      isNoctaliaEnabled = config.local.desktop.noctalia.enable or false;
    in
    {
      imports = [
        inputs.home-manager.nixosModules.home-manager
      ];

      config = lib.mkIf cfg.enable {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          backupFileExtension = "backup";
          extraSpecialArgs = {
            inherit
              inputs
              system
              user
              isNoctaliaEnabled
              ;
          };
          sharedModules = [
            gitTools
            inputs.zen-browser.homeModules.default
            inputs.nvf.homeModules.default

          ];
          users.${user.name}.imports = [
            ./_helpers/nixos/home.nix
          ];
        };
      };
    };
}
