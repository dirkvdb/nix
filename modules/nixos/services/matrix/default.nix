{ lib, config, ... }:
let
  cfg = config.local.services.matrix;
in
{
  options.local.services.matrix = {
    enable = lib.mkEnableOption "the Tuwunel Matrix homeserver";
    serverName = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "Matrix server name used in user and room IDs.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.matrix-tuwunel = {
      enable = true;
      settings.global = {
        server_name = cfg.serverName;
        address = [ "127.0.0.1" ];
        port = [ 6167 ];
        allow_registration = false;
        allow_federation = false;
        allow_encryption = true;
        max_request_size = 100 * 1024 * 1024;
      };
    };
  };
}
