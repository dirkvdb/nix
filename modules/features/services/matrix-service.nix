{
  flake.modules.nixos.matrix-service =
    { lib, config, ... }:
    let
      cfg = config.local.services.matrix;
    in
    {
      options.local.services.matrix = {
        enable = lib.mkEnableOption "the Tuwunel Matrix homeserver";
        registration.enable = lib.mkEnableOption "open Matrix account registration without a token";
        listenAddress = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "127.0.0.1";
          description = "IP address that the Tuwunel HTTP listener binds to.";
        };
        oidc.clientUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.nonEmptyStr;
          default = null;
          description = "HTTPS homeserver URL used as the issuer for Tuwunel's built-in OIDC server.";
        };
        serverName = lib.mkOption {
          type = lib.types.nonEmptyStr;
          description = "Matrix server name used in user and room IDs.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = !cfg.registration.enable || cfg.oidc.clientUrl != null;
            message = "Matrix registration requires local.services.matrix.oidc.clientUrl.";
          }
        ];

        services.matrix-tuwunel = {
          enable = true;

          settings.global = {
            server_name = cfg.serverName;
            address = [ cfg.listenAddress ];
            port = [ 6167 ];
            allow_registration = cfg.registration.enable;
            yes_i_am_very_very_sure_i_want_an_open_registration_server_prone_to_abuse = cfg.registration.enable;
            oidc_native_auth = cfg.oidc.clientUrl != null;
            well_known.client = lib.mkIf (cfg.oidc.clientUrl != null) cfg.oidc.clientUrl;
            allow_federation = false;
            allow_encryption = true;
            max_request_size = 100 * 1024 * 1024;
          };
        };
      };
    };
}
