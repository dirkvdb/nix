{
  flake.modules.generic.teams =
    {
      config,
      pkgs,
      lib,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.teams;
      mkUserHome = mkHome user.name;
    in
    {
      options.local.apps.teams = {
        enable = lib.mkEnableOption "Teams for Linux";
      };

      config = lib.mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isLinux) (mkUserHome {
        home.packages = [ pkgs.teams-for-linux ];

        xdg.configFile."teams-for-linux/config.json".text = builtins.toJSON {
          tray.iconType = "light";
          performance.disableGpu = false;
          incomingCalls.toast = true;
          secure = true; # for camera to work
        };
      });
    };
}
