{
  flake.modules.nixos.hermes-service =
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
      baseUrl = "http://mini.fritz.box:13305/v1";

      # Resolved GitHub inputs expose the commit, not the requested release tag.
      lock = builtins.fromJSON (builtins.readFile ../../../flake.lock);
      hermesInput = lock.nodes.${lock.nodes.${lock.root}.inputs.hermes-agent};
      hermesTag = hermesInput.original.ref or "";
      hermesVersion =
        if builtins.match "v[0-9]+[.][0-9]+[.][0-9]+" hermesTag != null then
          lib.removePrefix "v" hermesTag
        else
          throw "The Hermes Agent package requires a vMAJOR.MINOR.PATCH flake input tag.";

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

        contextLength = lib.mkOption {
          type = lib.types.ints.positive;
          default = 65536;
          description = "Context window in tokens for the default model.";
        };

        fallbackModels = lib.mkOption {
          type = lib.types.listOf lib.types.nonEmptyStr;
          default = [ ];
          description = "Ordered fallback model IDs served by the same custom provider.";
        };

        firecrawlUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.nonEmptyStr;
          default = null;
          description = "Base URL of a self-hosted Firecrawl API for web extraction.";
        };

        mistral.enable = lib.mkEnableOption "Mistral AI as a selectable provider with an API key from SOPS";

        matrix = {
          enable = lib.mkEnableOption "the Matrix gateway with credentials from SOPS";
          e2ee.enable = lib.mkEnableOption "requiring end-to-end encryption support for the Matrix gateway";
          homeserver = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = "Matrix homeserver base URL.";
          };
          userId = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = "Full Matrix user ID for the Hermes account.";
          };
          homeRoom = lib.mkOption {
            type = lib.types.nullOr lib.types.nonEmptyStr;
            default = null;
            description = "Matrix room ID used as the default destination for Hermes notifications.";
          };
          allowedUsers = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Full Matrix user IDs permitted to interact with Hermes.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        users.users.${user}.linger = true;

        assertions = [
          {
            assertion = config.local.apps.sops.enable;
            message = "local.services.hermes requires local.apps.sops.enable for MCP credentials";
          }
        ];

        sops = lib.mkMerge [
          (lib.mkIf cfg.mistral.enable {
            secrets."hermes/mistral_api_key" = { };
            templates."hermes-mistral-env" = {
              owner = user;
              mode = "0400";
              content = ''
                MISTRAL_API_KEY='${config.sops.placeholder."hermes/mistral_api_key"}'
              '';
            };
          })
          (lib.mkIf cfg.matrix.enable {
            secrets."hermes/matrix_password" = { };
            templates."hermes-matrix-env" = {
              owner = user;
              mode = "0400";
              content = ''
                MATRIX_PASSWORD='${config.sops.placeholder."hermes/matrix_password"}'
              '';
            };
          })
          {
            secrets.home_assistant_mcp_endpoint = { };
            templates."hermes-home-assistant-env" = {
              owner = user;
              mode = "0400";
              content = ''
                HOME_ASSISTANT_MCP_ENDPOINT='${config.sops.placeholder.home_assistant_mcp_endpoint}'
                HOME_ASSISTANT_TOKEN='${config.sops.placeholder.home_assistant_api_key}'
              '';
            };
            secrets."hermes/openobserve_mcp_basic_auth" = { };
            templates."hermes-openobserve-env" = {
              owner = user;
              mode = "0400";
              # Store base64(service-account-email:token), without the Basic prefix.
              content = ''
                OPENOBSERVE_MCP_BASIC_AUTH='${config.sops.placeholder."hermes/openobserve_mcp_basic_auth"}'
              '';
            };
          }
        ];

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
            # Upstream's Nix build stamps 0.0.0 unless given a release version.
            package = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
              version = hermesVersion;
            };
            extraPackages = [ pkgs.signal-cli ];
            extraDependencyGroups = lib.optional (cfg.matrix.enable && cfg.matrix.e2ee.enable) "matrix-e2ee";

            backend.mode = "none";
            mcpServers.dockhand-nas = lib.mkIf config.local.apps.mcp.dockhand.enable {
              inherit (config.home-manager.users.${user}.programs.mcp.servers.dockhand) command;
            };
            mcpServers.dockhand-mediastation =
              lib.mkIf (config.local.apps.mcp.dockhand.enable && config.quadlets.dockhand.mcp.enable)
                {
                  inherit (config.home-manager.users.${user}.programs.mcp.servers.dockhand-mediastation)
                    command
                    ;
                };
            mcpServers.home-assistant = {
              url = "\${HOME_ASSISTANT_MCP_ENDPOINT}";
              headers.Authorization = "Bearer \${HOME_ASSISTANT_TOKEN}";
            };
            mcpServers.openobserve = {
              url = "http://nas.fritz.box:9429/api/default/mcp";
              headers.Authorization = "Basic \${OPENOBSERVE_MCP_BASIC_AUTH}";
            };
            mcpServers.victorialogs = {
              enabled = false;
              url = "http://nas.fritz.box:9429/mcp";
            };

            # Activation rewrites ~/.hermes/.env from these sources.
            environment = lib.mkMerge [
              (lib.mkIf (cfg.firecrawlUrl != null) { FIRECRAWL_API_URL = cfg.firecrawlUrl; })
              (lib.mkIf cfg.matrix.enable (
                {
                  MATRIX_HOMESERVER = cfg.matrix.homeserver;
                  MATRIX_USER_ID = cfg.matrix.userId;
                }
                // lib.optionalAttrs (cfg.matrix.homeRoom != null) {
                  MATRIX_HOME_ROOM = cfg.matrix.homeRoom;
                }
                // lib.optionalAttrs (cfg.matrix.allowedUsers != [ ]) {
                  MATRIX_ALLOWED_USERS = lib.concatStringsSep "," cfg.matrix.allowedUsers;
                }
                // lib.optionalAttrs cfg.matrix.e2ee.enable {
                  MATRIX_E2EE_MODE = "required";
                }
              ))
            ];
            environmentFiles = [
              config.sops.templates."hermes-home-assistant-env".path
              config.sops.templates."hermes-openobserve-env".path
            ]
            ++ lib.optional cfg.matrix.enable config.sops.templates."hermes-matrix-env".path
            ++ lib.optional cfg.mistral.enable config.sops.templates."hermes-mistral-env".path;

            settings = {
              inherit webapp;
              web = {
                extract_backend = if cfg.firecrawlUrl == null then "keenable" else "firecrawl";
              }
              // lib.optionalAttrs (cfg.firecrawlUrl != null) {
                keyless_fallback = false;
              };

              model = {
                provider = "custom";
                default = cfg.model;
                base_url = baseUrl;
                context_length = cfg.contextLength;
              };

              fallback_providers = map (model: {
                inherit model;
                provider = "custom";
                base_url = baseUrl;
              }) cfg.fallbackModels;
            }
            // lib.optionalAttrs cfg.mistral.enable {
              providers.mistral = {
                name = "Mistral AI";
                base_url = "https://api.mistral.ai/v1";
                key_env = "MISTRAL_API_KEY";
              };
            };
          };
        };
      };
    };
}
