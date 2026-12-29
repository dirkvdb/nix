{
  flake.modules.generic.opencode =
    {
      lib,
      config,
      inputs,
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
      dockhandEnabled = config.local.apps.mcp.dockhand.enable or false;
      jenkinsRmaEnabled = config.local.apps.mcp.jenkins-rma.enable or false;
      jiraEnabled =
        (config.local.apps.mcp.jira.enable or false) && config.local.services.vpnjumphost.enable;
      workplacifyEnabled = config.local.apps.mcp.workplacify.enable or false;
      mkUserHome = mkHome user.name;
      jiraCommand = inputs.home-manager.lib.hm.mcp.mkEnvFilesWrapper {
        inherit pkgs;
        name = "jira";
        server = config.home-manager.users.${user.name}.programs.mcp.servers.jira;
      };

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
          timeout = {
            startup = 330000;
            catalog = 330000;
            execution = 330000;
          };
        };
      };
      opencodeMcpSettings =
        solidcraftMcpSettings
        // lib.optionalAttrs (config.local.apps.mcp.lightcraft.enable or false) {
          lightcraft =
            let
              server = config.home-manager.users.${user.name}.programs.mcp.servers.lightcraft;
            in
            {
              type = "local";
              command = [ server.command ] ++ server.args;
            };
        }
        // lib.optionalAttrs (sopsAvailable && dockhandEnabled) {
          dockhand = {
            type = "local";
            command = [ config.home-manager.users.${user.name}.programs.mcp.servers.dockhand.command ];
          };
        }
        // lib.optionalAttrs (sopsAvailable && jenkinsRmaEnabled) {
          jenkins-rma = {
            type = "local";
            command = [ config.home-manager.users.${user.name}.programs.mcp.servers.jenkins-rma.command ];
          };
        }
        // lib.optionalAttrs (sopsAvailable && jiraEnabled) {
          jira = {
            type = "local";
            command = [ "${jiraCommand}" ];
          };
        }
        // lib.optionalAttrs workplacifyEnabled {
          workplacify = {
            type = "remote";
            url = "https://workplacify.marvin.vito.be/api/mcp";
            oauth = {
              client_id = "workplacify-mcp";
              scope = "openid profile email";
              callback_port = 33418;
              redirect_uri = "http://127.0.0.1:33418/callback";
            };
          };
        };
      opencodeSettings = opencodeBaseSettings // {
        mcp.servers = opencodeMcpSettings;
      };
    in
    {
      options.local.apps.opencode.enable = lib.mkEnableOption "OpenCode AI coding agent";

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
              settings = lib.optionalAttrs (!sopsAvailable) opencodeSettings;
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
    };
}
