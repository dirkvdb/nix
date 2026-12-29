{
  flake.modules.generic.ssh =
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
    };

  flake.modules.nixos.ssh =
    { lib, config, ... }:
    let
      inherit (config.local) user;
      cfg = config.local.services.ssh;
    in
    {
      options.local.services.ssh = {
        enable = lib.mkEnableOption "Enable SSH server";

        disablePasswordAuth = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Disable password-based authentication (only allow key-based auth)";
        };
      };

      config = lib.mkIf cfg.enable {
        users.users.${user.name}.openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHrllPbgamZCEqQMn/cpM2cKoQKPS84DHX6q0Bej+M1F dirk"
        ];

        services = {
          openssh = {
            enable = true;
            settings = {
              PermitRootLogin = "no";
              PasswordAuthentication = !cfg.disablePasswordAuth;
              KbdInteractiveAuthentication = !cfg.disablePasswordAuth;
              # OpenSSH leaves forwarded Unix sockets behind on disconnect, so without
              # this the next session's RemoteForward to the same path (zed-remote-open)
              # fails. Only affects paths the logged-in user can already write.
              StreamLocalBindUnlink = true;
            };
          };
        };

        programs.ssh.startAgent = true;
        security.pam.sshAgentAuth.enable = true;
      };
    };
}
