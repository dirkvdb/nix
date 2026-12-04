{
  lib,
  config,
  pkgs,
  options,
  mkHome,
  llmAgentsPkgs,
  unstablePkgs,
  ...
}:
let
  inherit (config.local) user;
  cfg = config.local.apps.opencode;
  sopsEnabled = config.local.apps.sops.enable or false;
  sopsAvailable = options ? sops.templates;
  jiraEnabled =
    (config.local.apps.mcp.jira.enable or false) && config.local.services.vpnjumphost.enable;
  mkUserHome = mkHome user.name;

  opencodeBaseSettings = {
    "$schema" = "https://opencode.ai/config.json";
    enabled_providers = [
      "openai"
      "github-copilot"
    ];
    permission = {
      "*" = "allow";
      bash = {
        "*" = "allow";
        sudo = "deny";
        "sudo *" = "deny";
      };
    };
  };
  solidcraftEnabled = config.local.apps.mcp.solidcraft.enable or false;
  solidcraftMcpSettings = lib.optionalAttrs solidcraftEnabled {
    solidcraft = {
      type = "local";
      command = [
        "${unstablePkgs.solidcraft}/bin/solidcraft-cli"
        "mcp"
      ];
      enabled = true;
      timeout = 330000;
    };
  };
  opencodeMcpSettings =
    solidcraftMcpSettings
    // lib.optionalAttrs jiraEnabled {
      jira = {
        type = "local";
        command = [
          "uvx"
          "mcp-atlassian"
        ];
        environment = {
          JIRA_URL = config.sops.placeholder.jira_url;
          JIRA_USERNAME = config.sops.placeholder.vito_username;
          JIRA_API_TOKEN = config.sops.placeholder.jira_api_token;
        };
        enabled = true;
      };
    }
    // lib.optionalAttrs cfg.homeAssistantMcp.enable {
      "home-assistant" = {
        type = "local";
        command = [
          "uvx"
          "--with"
          "mcp<2"
          "mcp-proxy"
          "--transport=streamablehttp"
          "--stateless"
          "https://ha.egstraat.synology.me/api/mcp"
        ];
        environment.API_ACCESS_TOKEN = config.sops.placeholder.home_assistant_api_key;
        enabled = true;
      };
    };
  opencodeSettings = opencodeBaseSettings // {
    mcp = opencodeMcpSettings;
  };
in
{
  options.local.apps.opencode = {
    enable = lib.mkEnableOption "OpenCode AI coding agent";
    homeAssistantMcp.enable = lib.mkEnableOption "Home Assistant MCP server";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      (lib.optionalAttrs sopsAvailable {
        assertions = [
          {
            assertion = sopsEnabled;
            message = "local.apps.opencode.enable requires local.apps.sops.enable for the OpenCode configuration template.";
          }
        ];

        # Keep the generated OpenCode configuration out of the world-readable Nix store.
        sops.templates."opencode-config" = {
          path = "/home/${user.name}/.config/opencode/opencode.json";
          owner = user.name;
          mode = "0400";
          content = builtins.toJSON opencodeSettings;
        };
      })
      (mkUserHome {
        programs.opencode = {
          enable = true;
          package = llmAgentsPkgs.opencode2;
          settings = lib.optionalAttrs (!sopsAvailable) (
            opencodeBaseSettings
            // {
              mcp = solidcraftMcpSettings;
            }
          );
        };

        home.packages = [
          pkgs.uv
        ]
        ++ lib.optional (
          !config.local.headless && pkgs.stdenv.hostPlatform.isLinux
        ) llmAgentsPkgs.opencode2-desktop;
      })
    ]
  );
}
