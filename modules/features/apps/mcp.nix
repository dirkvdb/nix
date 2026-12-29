{
  flake.modules.nixos.mcp =
    {
      config,
      lib,
      pkgs,
      unstablePkgs,
      ...
    }:

    let
      user = config.local.user.name;
      vpnjumphostEnabled = config.local.services.vpnjumphost.enable;
      jiraEnabled = config.local.apps.mcp.jira.enable && vpnjumphostEnabled;
      jenkinsRmaEnabled = config.local.apps.mcp.jenkins-rma.enable;
      dockhandEnabled = config.local.apps.mcp.dockhand.enable;
      mcpProxyPython = pkgs.python3.withPackages (ps: [
        (ps.toPythonModule pkgs.mcp-proxy)
        ps.socksio
      ]);
      jenkinsRmaCommand = pkgs.writeScript "jenkins-rma-mcp" ''
        #!${mcpProxyPython}/bin/python3
        import asyncio
        import os
        from pathlib import Path

        from httpx import BasicAuth
        from mcp_proxy.streamablehttp_client import run_streamablehttp_client

        # Only this MCP process uses the tunnel, and inherited exclusions cannot bypass it.
        proxy = "socks5h://${config.local.services.vpnjumphost.socksProxyUrl}"
        os.environ.update(
            HTTP_PROXY=proxy, HTTPS_PROXY=proxy, http_proxy=proxy, https_proxy=proxy,
            NO_PROXY="", no_proxy="",
        )

        token = Path(${builtins.toJSON config.sops.secrets.jenkins_rma_mcp_token.path}).read_text().strip()
        if not token:
            raise SystemExit("The Jenkins RMA MCP credential is empty.")

        asyncio.run(run_streamablehttp_client(
            "https://jenkins-rma.int.vito.be/mcp-server/mcp",
            auth=BasicAuth(${builtins.toJSON config.local.apps.mcp.jenkins-rma.username}, token),
        ))
      '';
      mkDockhandCommand =
        host: token:
        pkgs.writeScript "dockhand-mcp" ''
          #!${mcpProxyPython}/bin/python3
          import asyncio
          import os
          from pathlib import Path

          from mcp_proxy.streamablehttp_client import run_streamablehttp_client

          token = Path(${builtins.toJSON config.sops.secrets.${token}.path}).read_text().strip()
          if not token:
              raise SystemExit("The Dockhand MCP token is empty.")

          # Keep the connection direct even when the client inherits proxy settings.
          no_proxy = ",".join(filter(None, [os.environ.get("no_proxy", os.environ.get("NO_PROXY")), ${builtins.toJSON host}]))
          os.environ.update(NO_PROXY=no_proxy, no_proxy=no_proxy)

          asyncio.run(run_streamablehttp_client(
              "http://${host}:8222/mcp",
              headers={"Authorization": f"Bearer {token}"},
          ))
        '';
    in
    {
      options.local.apps.mcp.dockhand.enable =
        lib.mkEnableOption "Dockhand MCP integration for AI clients";

      options.local.apps.mcp.jenkins-rma = {
        enable = lib.mkEnableOption "Jenkins RMA MCP integration in OpenCode and Zed";
        username = lib.mkOption {
          type = lib.types.nonEmptyStr;
          description = "Jenkins user ID paired with the raw API token from SOPS.";
        };
      };

      options.local.apps.mcp.jira.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the Jira Atlassian MCP server.";
      };

      options.local.apps.mcp.lightcraft.enable =
        lib.mkEnableOption "LightCraft MCP integration for AI clients";

      options.local.apps.mcp.solidcraft.enable =
        lib.mkEnableOption "Solidcraft MCP integration for AI clients";

      options.local.apps.mcp.workplacify.enable =
        lib.mkEnableOption "Workplacify MCP integration in OpenCode";

      config.assertions =
        lib.optional jenkinsRmaEnabled {
          assertion = vpnjumphostEnabled;
          message = "local.apps.mcp.jenkins-rma.enable requires local.services.vpnjumphost.enable.";
        }
        ++ lib.optional dockhandEnabled {
          assertion = config.local.apps.sops.enable;
          message = "local.apps.mcp.dockhand.enable requires local.apps.sops.enable.";
        };

      config.home-manager.users.${user} = {
        programs.mcp = {
          enable = true;
          servers.dockhand = lib.mkIf dockhandEnabled {
            command = "${mkDockhandCommand "nas.fritz.box" "dockhand_nas_mcp_token"}";
          };
          servers.dockhand-mediastation = lib.mkIf (dockhandEnabled && config.quadlets.dockhand.mcp.enable) {
            command = "${mkDockhandCommand "127.0.0.1" "dockhand_mediastation_mcp_token"}";
          };
          servers.jenkins-rma = lib.mkIf jenkinsRmaEnabled {
            command = "${jenkinsRmaCommand}";
          };
          servers.lightcraft = lib.mkIf config.local.apps.mcp.lightcraft.enable {
            command = "${unstablePkgs.lightcraft}/bin/lightcraft-cli";
            args = [ "mcp" ];
          };
          servers.solidcraft = lib.mkIf config.local.apps.mcp.solidcraft.enable {
            command = "${unstablePkgs.solidcraft}/bin/solidcraft-cli";
            args = [ "mcp" ];
          };
          servers.jira = lib.mkIf jiraEnabled {
            command = "uvx";
            args = [ "mcp-atlassian" ];
            env = {
              JIRA_URL.file = config.sops.secrets.jira_url.path;
              JIRA_USERNAME.file = config.sops.secrets.vito_username.path;
              JIRA_API_TOKEN.file = config.sops.secrets.jira_api_token.path;
            };
          };

        };

        programs.zed-editor.enableMcpIntegration = true;
      };
    };
}
