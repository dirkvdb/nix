{
  config,
  inputs,
  lib,
  mkHome,
  pkgs,
  ...
}:
let
  cfg = config.local.apps.skwir;
in
{
  options.local.apps.skwir.enable = lib.mkEnableOption "Skwir file manager";

  config = lib.mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isLinux) (
    mkHome config.local.user.name {
      imports = [ inputs.skwir.homeManagerModules.default ];

      programs.skwir = {
        enable = true;
        package = pkgs.skwir;
        mutableSettings = true;
        settings.plugins.vim.enabled = true;
      };
    }
  );
}
