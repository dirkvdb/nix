{
  flake.modules.generic.wordcraft =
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
      wordcraft = unstablePkgs.wordcraft;
      desktopFile = "ai.storyteller.wordcraft.desktop";
    in
    {
      options.local.apps.wordcraft.enable = lib.mkEnableOption "WordCraft";

      config = lib.mkIf (cfg.enable && !isHeadless && pkgs.stdenv.hostPlatform.isLinux) (mkUserHome {
        home.packages = [ wordcraft ];

        # WordCraft opens under XWayland when DISPLAY is set, bypassing fractional scaling.
        xdg.dataFile."applications/${desktopFile}".source = pkgs.runCommand desktopFile { } ''
          substitute ${wordcraft}/share/applications/${desktopFile} "$out" \
            --replace-fail "Exec=wordcraft %F" "Exec=env -u DISPLAY wordcraft %F"
        '';
      });
    };
}
