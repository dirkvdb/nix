{
  flake.modules.darwin.bitwarden =
    {
      lib,
      config,
      ...
    }:
    let
      cfg = config.local.apps.bitwarden;
    in
    {
      config = lib.mkIf cfg.enable {
        homebrew = {
          casks = [
            "bitwarden"
          ];
        };
      };
    };

  flake.modules.generic.bitwarden =
    {
      lib,
      pkgs,
      config,
      mkHome,
      system,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.bitwarden;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless;
      isLinux = lib.hasSuffix "linux" system;
      installDesktop = isLinux && !isHeadless;
    in
    {
      options.local.apps.bitwarden = {
        enable = lib.mkEnableOption "Bitwarden password manager";
      };

      config = lib.mkIf cfg.enable (mkUserHome {
        home.packages = [
          pkgs.bitwarden-cli
        ]
        ++ lib.optional installDesktop pkgs.bitwarden-desktop;
      });
    };
}
