{
  flake.modules.nixos.fladder =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.apps.fladder;
    in
    {
      options.local.apps.fladder = {
        enable = lib.mkEnableOption "fladder";
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.fladder ];
      };
    };
}
