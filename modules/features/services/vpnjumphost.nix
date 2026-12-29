{
  flake.modules.generic.vpnjumphost = # Home-manager module for the VITO VPN jumphost.
    #
    # Uses the vpn-jumphost flake (github:VITO-RMA/vpn-jumphost) which provides
    # a single Rust binary (`jumphost`) that manages:
    #   - F5 cookie validation and browser-based refresh (Chromium via CDP)
    #   - openconnect + ocproxy lifecycle (userspace tunnel, no sudo)
    #   - Routing SOCKS5 proxy (per-domain VPN-vs-direct routing)
    #   - PAC HTTP server
    #   - Sleep/wake detection and automatic reconnection
    #
    # SOPS renders the endpoint and its bypass hostname into the runtime config
    # linked at ~/.config/vpn-jumphost/config.toml.
    # Credentials (username + password) are read from sops secrets:
    #   /run/secrets/vito_username
    #   /run/secrets/vito_password

    {
      config,
      lib,
      options,
      pkgs,
      mkHome,
      ...
    }:

    let
      inherit (config.local) user;
      cfg = config.local.services.vpnjumphost;
      sopsAvailable = options ? sops.templates;
      mkUserHome = mkHome user.name;

      configName = "vpn-jumphost-config.toml";
      configLink = pkgs.runCommand "vpn-jumphost-config-link" { } ''
        ln -s ${lib.escapeShellArg config.sops.templates.${configName}.path} "$out"
      '';

    in
    {
      options.local.system.network.proxy.pacUrl = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "URL pointing to the PAC file. Set automatically when local.services.vpnjumphost.pac.enable is true.";
      };

      options.local.services.vpnjumphost = {
        enable = lib.mkEnableOption "VITO VPN jumphost (openconnect + ocproxy SOCKS5 userspace tunnel)";

        vpnProtocol = lib.mkOption {
          type = lib.types.str;
          default = "f5";
          description = "OpenConnect protocol identifier.";
        };

        socksPort = lib.mkOption {
          type = lib.types.port;
          default = 1080;
          description = "SOCKS5 listen port for ocproxy (upstream of routing proxy).";
        };

        domains = {
          proxy = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
              "vito.be"
              "vito.local"
              "int.vito.be"
              "int.energyville.be"
              "outlook.office365.com"
              "outlook.cloud.microsoft.com"
              "login.microsoftonline.com"
              "vitoresearch.atlassian.net"
              "atlassian.com"
            ];
            description = "Domains routed through the VPN tunnel.";
          };

          direct = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Additional domains that must always bypass the tunnel, alongside the VPN endpoint hostname.";
          };
        };

        socksProxyUrl = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "127.0.0.1:${toString cfg.socksPort}";
          description = "SOCKS5 proxy address (host:port) derived from socksPort. Read-only; consumed by other modules (e.g. SSH ProxyCommand).";
        };

        autostart = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether the vpn-jumphost systemd user service starts automatically with the graphical session.";
        };

        pac = {
          enable = lib.mkEnableOption "PAC proxy auto-configuration (served by the jumphost binary over HTTP)";

          port = lib.mkOption {
            type = lib.types.port;
            default = 8091;
            description = "Port for the built-in PAC HTTP server.";
          };
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            assertions = [
              {
                assertion = sopsAvailable && (config.local.apps.sops.enable or false);
                message = "local.services.vpnjumphost.enable requires system-level SOPS support and local.apps.sops.enable for the VPN endpoint configuration.";
              }
            ];

            local.system.network.proxy.pacUrl =
              lib.mkIf cfg.pac.enable "http://127.0.0.1:${toString cfg.pac.port}/proxy.pac";
          }
          (lib.optionalAttrs sopsAvailable {
            sops.secrets."vito_vpn/url" = { };
            sops.secrets."vito_vpn/host" = { };
            sops.templates.${configName} = {
              owner = user.name;
              mode = "0400";
              content = ''
                vpn_url = ${builtins.toJSON config.sops.placeholder."vito_vpn/url"}
                vpn_protocol = ${builtins.toJSON cfg.vpnProtocol}
                socks_port = ${toString cfg.socksPort}
                ocproxy_keepalive = 60
                check_interval = 300
                verbose = true
                serve_pac = true

                [domains]
                proxy = ${builtins.toJSON cfg.domains.proxy}
                direct = ${builtins.toJSON ([ config.sops.placeholder."vito_vpn/host" ] ++ cfg.domains.direct)}

                [credentials]
                username_file = "/run/secrets/vito_username"
                password_file = "/run/secrets/vito_password"
              '';
            };
          })
          (mkUserHome {

            home.packages = [
              pkgs.vpn-jumphost

              # Toggle VPN jumphost
              (pkgs.writeShellScriptBin "nixcfg-toggle-vpn-jumphost" ''
                if systemctl --user is-active --quiet vpn-jumphost.service; then
                  systemctl --user stop vpn-jumphost.service
                  notify-desktop "VPN jumphost stopped"
                else
                  systemctl --user start vpn-jumphost.service
                  notify-desktop "VPN jumphost started"
                fi
              '')
            ];

            programs.git.settings.http = {
              "http://git.vito.be/".proxy = "socks5h://${cfg.socksProxyUrl}";
              "https://git.vito.be/".proxy = "socks5h://${cfg.socksProxyUrl}";
            };

            xdg.configFile."vpn-jumphost/config.toml".source = configLink;

            systemd.user.services.vpn-jumphost = {
              Unit = {
                Description = "VPN jumphost (openconnect + ocproxy, supervised)";
                After = [
                  "network-online.target"
                  "graphical-session.target"
                ];
                Wants = [
                  "network-online.target"
                  "graphical-session.target"
                ];
                StartLimitIntervalSec = 600;
                StartLimitBurst = 3;
              };

              Service = {
                Type = "simple";
                ExecStart = "${pkgs.vpn-jumphost}/bin/jumphost run";
                KillSignal = "SIGTERM";
                TimeoutStopSec = 15;
                Restart = "on-failure";
                RestartSec = 15;
                # Allow time for browser-based MFA if cookie refresh is needed.
                TimeoutStartSec = 360;
              };

              Install = lib.mkIf cfg.autostart {
                WantedBy = [ "graphical-session.target" ];
              };
            };

          })
        ]
      );
    };
}
