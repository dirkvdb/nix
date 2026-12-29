{
  flake.modules.generic.gridcraft =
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
      cfg = config.local.apps.gridcraft;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless or false;
    in
    {
      options.local.apps.gridcraft = {
        enable = lib.mkEnableOption "GridCraft";

        mimeTypes = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
          ];
          description = "MIME types for which GridCraft is the default handler.";
        };
      };

      config = lib.mkIf (cfg.enable && !isHeadless && pkgs.stdenv.hostPlatform.isLinux) (mkUserHome {
        home.packages = [ unstablePkgs.gridcraft ];

        xdg.mimeApps.defaultApplications = lib.genAttrs cfg.mimeTypes (
          _: "ai.storyteller.gridcraft.desktop"
        );
      });
    };
}
