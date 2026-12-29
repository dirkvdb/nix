{
  flake.modules.generic.skhd =
    {
      lib,
      config,

      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.skhd;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless;
    in
    {
      options.local.apps.skhd = {
        enable = lib.mkEnableOption "Hotkey manager";
      };

      config = lib.mkIf (cfg.enable && !isHeadless) (mkUserHome {
        services.skhd = {
          enable = true;
          config = ''

            alt - d : zed¡
            alt - b : open -na zen
            alt - e : open ${user.homeDir}
          '';
        };
      });
    };
}
