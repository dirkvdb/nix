{
  flake.modules.nixos.nordvpn =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.services.nordvpn;
      inherit (config.local) user;
    in
    {

      options.local.services.nordvpn = {
        enable = lib.mkEnableOption "NordVPN service";

        localDns = lib.mkEnableOption "Resolve .arr domains through the home FRITZ!Box while connected to NordVPN";
      };

      config = lib.mkIf cfg.enable {
        services.nordvpn = {
          enable = true;
          package =
            if config.local.desktop.enable then
              pkgs.nordvpn
            else
              pkgs.nordvpn // { gui = pkgs.emptyDirectory; };
        };

        users.users.${user.name}.extraGroups = [ "nordvpn" ];

        networking.firewall.checkReversePath = "loose";

        # ~arr takes precedence over NordVPN’s ~. route.
        services.resolved.settings.Resolve = lib.mkIf cfg.localDns {
          DNS = "10.10.0.1";
          Domains = "~arr";
        };

        # Reapply LAN discovery whenever the daemon starts (including restarts).
        systemd.services.nordvpnd.postStart = ''
          export HOME=/tmp
          for i in $(seq 1 10); do
            nordvpn status >/dev/null 2>&1 && break
            sleep 1
          done
          nordvpn set lan-discovery on || true
        '';
      };
    };
}
