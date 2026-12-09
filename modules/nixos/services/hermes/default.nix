{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.local.services.hermes;
  user = config.local.user.name;
  homepage = config.services.homepage-dashboard;

  webapp = {
    enabled = true;
    host = cfg.lanAddress;
    port = 9119;
    public_url = cfg.publicUrl;
  };
in
{
  options.local.services.hermes = {
    enable = lib.mkEnableOption "Hermes Agent CLI, gateway and Webapp";

    lanAddress = lib.mkOption {
      type = lib.types.str;
      description = "Literal LAN IP address for the gateway Webapp listener.";
    };

    publicUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://${homepage.publicHostName}:${toString webapp.port}";
      description = "Canonical Webapp URL used for host validation and sign-in callbacks.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      description = "Default model ID served by the custom provider.";
    };

    whatsapp.enable = lib.mkEnableOption "the WhatsApp gateway in self-chat mode, with the allowed user and home channel from sops";
  };

  config = lib.mkIf cfg.enable {
    users.users.${user}.linger = true;

    assertions = [
      {
        assertion = !cfg.whatsapp.enable || config.local.apps.sops.enable;
        message = "local.services.hermes.whatsapp requires local.apps.sops.enable";
      }
    ];

    sops = lib.mkIf cfg.whatsapp.enable {
      secrets."hermes/whatsapp_allowed_users" = { };
      secrets."hermes/whatsapp_home_channel" = { };
      # Read by the Home Manager activation, which runs as the user.
      templates."hermes-whatsapp-env" = {
        owner = user;
        mode = "0400";
        content = ''
          WHATSAPP_ALLOWED_USERS=${config.sops.placeholder."hermes/whatsapp_allowed_users"}
          WHATSAPP_HOME_CHANNEL=${config.sops.placeholder."hermes/whatsapp_home_channel"}
        '';
      };
    };

    services.homepage-dashboard.services = lib.mkIf homepage.enable [
      {
        AI = [
          {
            Hermes = {
              href = cfg.publicUrl;
              description = "Hermes gateway Webapp";
              icon = "mdi-robot";
              siteMonitor = cfg.publicUrl;
            };
          }
        ];
      }
    ];

    home-manager.users.${user} = {
      imports = [ inputs.hermes-agent.homeManagerModules.default ];

      programs.hermes-agent.enable = true;

      services.hermes-agent = {
        enable = true;
        gateway.enable = true;
        extraPackages = [ pkgs.signal-cli ];

        backend.mode = "none";
        mcpServers.victorialogs.url = "http://nas.fritz.box:9429/mcp";

        # Activation rewrites ~/.hermes/.env from these, so every WhatsApp env key is declared here.
        environment = lib.mkIf cfg.whatsapp.enable {
          WHATSAPP_ENABLED = "true";
          WHATSAPP_MODE = "self-chat";
        };
        environmentFiles = lib.mkIf cfg.whatsapp.enable [
          config.sops.templates."hermes-whatsapp-env".path
        ];

        settings = {
          inherit webapp;

          model = {
            provider = "custom";
            default = cfg.model;
            base_url = "http://mini.fritz.box:13305/v1";
            context_length = 65536;
          };
        };
      };
    };
  };
}
