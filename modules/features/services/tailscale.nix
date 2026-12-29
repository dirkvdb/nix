{
  flake.modules.nixos.tailscale =
    { lib, config, ... }:
    let
      cfg = config.local.services.tailscale;

    in
    {
      options.local.services.tailscale = {
        enable = lib.mkEnableOption "Tailscale client";
        personalEnrollment = lib.mkEnableOption "Tailscale enrollment with an untagged, user-owned auth key";
      };

      config = lib.mkIf cfg.enable {
        sops.secrets.tailscale_personal_auth_key = lib.mkIf cfg.personalEnrollment {
          mode = "0400";
        };

        services.tailscale = {
          enable = true;
          authKeyFile = lib.mkDefault (
            if cfg.personalEnrollment then
              config.sops.secrets.tailscale_personal_auth_key.path
            else
              config.sops.secrets.tailscale_client_secret.path
          );
          extraUpFlags = lib.optional (!cfg.personalEnrollment) "--advertise-tags=tag:nixos" ++ [ "--reset" ];
          extraSetFlags = [
            "--operator=${config.local.user.name}"
          ];
        };
      };
    };
}
