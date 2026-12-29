{
  flake.modules.nixos.dockhand =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.quadlets.dockhand;
      mcpUnit = "podman-dockhand-mcp.service";

    in
    {
      imports = [ ../homepage.nix ];

      options.quadlets.dockhand = {
        enable = lib.mkEnableOption "the Dockhand Podman Quadlet";
        mcp.enable = lib.mkEnableOption "a loopback-only MCP server for Dockhand";
        origin = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "External HTTPS origin for Dockhand passkeys and the Homepage link";
        };
        stacksDirectory = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Host directory to mount at /opt/stacks in the Dockhand container";
        };
      };

      config = lib.mkIf cfg.enable {
        virtualisation.podman = {
          enable = true;
          dockerSocket.enable = true;
        };
        networking.firewall.allowedTCPPorts = [ 3000 ];

        services.homepage-dashboard.quadletEntries.Dockhand = {
          href =
            if cfg.origin != null then
              cfg.origin
            else
              "http://${config.services.homepage-dashboard.publicHostName}:3000";
          description = "Container and stack management";
          icon = "docker";
          siteMonitor = "http://127.0.0.1:3000";
        };

        systemd.packages = [
          (import ../generate-units.nix {
            inherit pkgs;
            podman = config.virtualisation.podman.package;
            name = "dockhand";
            serviceName = "podman-dockhand";
            text = config.environment.etc."containers/systemd/dockhand.container".text;
          })
        ]
        ++ lib.optional cfg.mcp.enable (
          import ../generate-units.nix {
            inherit pkgs;
            podman = config.virtualisation.podman.package;
            name = "dockhand-mcp";
            serviceName = "podman-dockhand-mcp";
            text = config.environment.etc."containers/systemd/dockhand-mcp.container".text;
          }
        );
        systemd.units."podman-dockhand.service".wantedBy = [ "multi-user.target" ];
        systemd.units.${mcpUnit} = lib.mkIf cfg.mcp.enable {
          wantedBy = [ "multi-user.target" ];
        };

        assertions = lib.optional cfg.mcp.enable {
          assertion = config.local.apps.sops.enable;
          message = "quadlets.dockhand.mcp.enable requires local.apps.sops.enable.";
        };

        sops.secrets.dockhand_mediastation_mcp_token = lib.mkIf cfg.mcp.enable {
          owner = config.local.user.name;
          mode = "0400";
        };
        sops.secrets.dockhand_mediastation_api_token = lib.mkIf cfg.mcp.enable {
          mode = "0400";
        };
        sops.templates."dockhand-mcp-env" = lib.mkIf cfg.mcp.enable {
          mode = "0400";
          restartUnits = [ mcpUnit ];
          content = ''
            MCP_AUTH_TOKEN=${config.sops.placeholder.dockhand_mediastation_mcp_token}
            DOCKHAND_API_TOKEN=${config.sops.placeholder.dockhand_mediastation_api_token}
          '';
        };

        environment.etc."containers/systemd/dockhand-mcp.container" = lib.mkIf cfg.mcp.enable {
          text = ''
            [Unit]
            Description=MCP server for local Dockhand
            Requires=podman-dockhand.service
            After=podman-dockhand.service
            ${lib.optionalString config.sops.useSystemdActivation ''
              Requires=sops-install-secrets.service
              After=sops-install-secrets.service
            ''}

            [Container]
            Image=ghcr.io/strausmann/mcp-dockhand@sha256:63fa44623f49342ef3ef689c9ca85f36abc453fe346b0b62c03e39154fa5bfb2
            ContainerName=dockhand-mcp
            ServiceName=podman-dockhand-mcp
            Network=host
            Environment=DOCKHAND_URL=http://127.0.0.1:3000
            Environment=MCP_HOST=127.0.0.1
            Environment=MCP_PORT=8222
            Environment=MCP_ALLOWED_HOSTS=127.0.0.1:8222
            Environment=MCP_READ_ONLY=true
            Environment=MCP_TOOLS_ALLOW=*,restart_container,update_stack_compose,validate_stack_compose,deploy_stack,update_stack_env,pull_image
            EnvironmentFile=${config.sops.templates."dockhand-mcp-env".path}

            [Service]
            # Do not contact Dockhand until the SOPS placeholder has been replaced by an API token.
            ExecCondition=${pkgs.gnugrep}/bin/grep -Eq '^dh_[A-Za-z0-9_-]+$' ${config.sops.secrets.dockhand_mediastation_api_token.path}
            Restart=always
            RestartSec=10
            TimeoutStartSec=900
          '';
        };

        environment.etc."containers/systemd/dockhand.container".text = ''
          [Unit]
          Description=Dockhand container management
          Wants=network-online.target
          After=network-online.target podman.socket
          Requires=podman.socket

          [Container]
          Image=docker.io/fnsys/dockhand:latest
          AutoUpdate=registry
          ContainerName=dockhand
          ServiceName=podman-dockhand
          User=0:0
          PublishPort=3000:3000
          Volume=/run/podman/podman.sock:/var/run/docker.sock
          Volume=/var/lib/dockhand:/var/lib/dockhand
          ${lib.optionalString (cfg.stacksDirectory != null) "Volume=${cfg.stacksDirectory}:/opt/stacks"}
          Environment=DATA_DIR=/var/lib/dockhand
          ${lib.optionalString (cfg.origin != null) "Environment=ORIGIN=${cfg.origin}"}
          ${lib.optionalString (cfg.stacksDirectory != null) "Environment=STACKS_DIR=/opt/stacks"}

          [Service]
          Restart=always
          RestartSec=5
          TimeoutStartSec=900
          TimeoutStopSec=90
          StateDirectory=dockhand
          StateDirectoryMode=0700

          [Install]
          WantedBy=multi-user.target
        '';
      };
    };
}
