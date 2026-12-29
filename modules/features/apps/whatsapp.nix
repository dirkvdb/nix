{
  flake.modules.nixos.whatsapp =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.apps.whatsapp;
    in
    {
      options.local.apps.whatsapp = {
        enable = lib.mkEnableOption "Install whatsapp";
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [
          pkgs.zapfast
        ];
      };
    };
}
