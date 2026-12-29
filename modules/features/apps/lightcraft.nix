{
  flake.modules.generic.lightcraft =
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
      cfg = config.local.apps.lightcraft;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless or false;
      lightcraft = unstablePkgs.lightcraft;
      desktopFile = "ai.storyteller.lightcraft.desktop";
    in
    {
      options.local.apps.lightcraft.enable = lib.mkEnableOption "LightCraft";

      config = lib.mkIf (cfg.enable && !isHeadless && pkgs.stdenv.hostPlatform.isLinux) (mkUserHome {
        home.packages = [ lightcraft ];

        # Prefer native Wayland so LightCraft gets the compositor's fractional scale.
        xdg.dataFile."applications/${desktopFile}".source = pkgs.runCommand desktopFile { } ''
          substitute ${lightcraft}/share/applications/${desktopFile} "$out" \
            --replace-fail "Exec=lightcraft %F" "Exec=env -u DISPLAY lightcraft %F"
        '';
      });
    };
}
