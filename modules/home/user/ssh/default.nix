{
  config,
  lib,
  mkHome,
  ...
}:
let
  inherit (config.local) user;
  winboatEnabled = config.local.apps.winboat.enable or false;
  socksProxyUrl = config.local.services.vpnjumphost.socksProxyUrl;
  vpnjumphostEnabled = config.local.services.vpnjumphost.enable;
  mkUserHome = mkHome user.name;
in
{
  options.local.ssh.supportsWarnWeakCrypto = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Whether the SSH client understands the WarnWeakCrypto directive.";
  };

  config = mkUserHome {
    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;

      settings = {
        mini = {
          HostName = "mini.fritz.box";
          User = "dirk";
          ForwardAgent = true;
          RequestTTY = "yes";
        };
        mediastation = {
          HostName = "mediastation.fritz.box";
          User = "dirk";
          ForwardAgent = true;
          RequestTTY = "yes";
        };
        work = {
          HostName = "p260182.fritz.box";
          User = "dirk";
          ForwardAgent = true;
          RequestTTY = "yes";
        };
        winboat = lib.mkIf winboatEnabled (
          {
            HostName = "127.0.0.1";
            User = "dirk";
            Port = 2222;
            ForwardAgent = true;
            SendEnv = [ "ARTIFACTORY_TOKEN" ];
          }
          // lib.optionalAttrs vpnjumphostEnabled {
            ExitOnForwardFailure = true;
            RemoteForward = "1080 ${socksProxyUrl}";
          }
        );
        inky = {
          HostName = "inky.fritz.box";
          User = "dirk";
          ForwardAgent = true;
        };
        odroid = {
          HostName = "odroid.fritz.box";
          User = "dirk";
        };
        macmini = {
          HostName = "macmini.fritz.box";
          User = "dirk";
          ForwardAgent = true;
        };
        nas = {
          HostName = "nas.fritz.box";
          User = "dirk";
          Port = 6987;
          SetEnv.TERM = "vt100";
          RequestTTY = "yes";
        }
        // lib.optionalAttrs config.local.ssh.supportsWarnWeakCrypto {
          WarnWeakCrypto = "no-pq-kex";
        };
        cluster = {
          HostName = "develop.marvin.vito.local";
          User = "vdboerd";
          ForwardAgent = true;
        };
        # SSH matches Host patterns against the requested alias, not HostName.
        "*cluster* *.vito.be *.vito.local" = lib.mkIf vpnjumphostEnabled {
          ProxyCommand = "nc -x 127.0.0.1:1080 -X 5 %h %p";
        };
      };
    };
  };
}
