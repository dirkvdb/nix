{
  lib,
  pkgs,
  unstablePkgs,
  config,
  mkHome,
  ...
}:
let
  inherit (config.local) user;
  cfg = config.local.apps.wordcraft;
  mkUserHome = mkHome user.name;
  isHeadless = config.local.headless or false;
in
{
  options.local.apps.wordcraft.enable = lib.mkEnableOption "WordCraft";

  config = lib.mkIf (cfg.enable && !isHeadless && pkgs.stdenv.hostPlatform.isLinux) (mkUserHome {
    home.packages = [ unstablePkgs.wordcraft ];
  });
}
