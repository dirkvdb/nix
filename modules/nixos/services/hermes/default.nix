{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.local.services.hermes;
  user = config.local.user.name;
  homepage = config.services.homepage-dashboard;
  webappUrl = "http://${homepage.publicHostName}:${toString webapp.port}";
  webapp = {
    enabled = true;
    host = cfg.lanAddress;
    port = 9119;
    public_url = webappUrl;
  };
in
{
  options.local.services.hermes = {
    enable = lib.mkEnableOption "Hermes Agent CLI, gateway and Webapp";

    lanAddress = lib.mkOption {
      type = lib.types.str;
      description = "Literal LAN IP address for the gateway Webapp listener.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      description = "Default model ID served by the custom provider.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${user}.linger = true;

    services.homepage-dashboard.services = lib.mkIf homepage.enable [
      {
        AI = [
          {
            Hermes = {
              href = webappUrl;
              description = "Hermes gateway Webapp";
              icon = "mdi-robot";
              siteMonitor = webappUrl;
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

        backend.mode = "none";
        mcpServers.victorialogs.url = "http://nas.fritz.box:9429/mcp";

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
