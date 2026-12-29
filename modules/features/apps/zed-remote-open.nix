{
  flake.modules.generic.zed-remote-open =
    {
      config,
      lib,
      pkgs,
      mkHome,
      ...
    }:
    # Open a path from an SSH session in the workstation's Zed (`ssh mini; zed .`),
    # for any host, without listing hosts.
    #
    # Workstation (receiver): one systemd user socket, %t/zed-open/socket, activated per
    # connection (no resident daemon). An ssh_config `Match sessiontype shell` block
    # reverse-forwards it into every interactive session and, via LocalCommand, records
    # which user/host/port that ssh process connected to. The receiver identifies the
    # ssh process at the other end of each connection by its PID, so it opens exactly
    # that host; the server only sends a path. Zed's own connections run commands, not
    # shells, so they do not match and do not forward.
    #
    # Server (sender): `zed-remote-open send` plus a fish `zed` function that sends in
    # SSH sessions and runs the local Zed otherwise.
    let
      inherit (config.local) user;
      cfg = config.local.apps.zedRemoteOpen;
      rcfg = cfg.receiver;
      mkUserHome = mkHome user.name;
      package = pkgs.zed-remote-open;
      exe = lib.getExe package;
      receiverEnabled = rcfg.enable && pkgs.stdenv.hostPlatform.isLinux;
      matchHeader =
        "Match sessiontype shell"
        + lib.optionalString (rcfg.hosts != [ "*" ]) " originalhost ${lib.concatStringsSep "," rcfg.hosts}";
    in
    {
      options.local.apps.zedRemoteOpen = {
        sender.enable = lib.mkOption {
          type = lib.types.bool;
          default = pkgs.stdenv.hostPlatform.isLinux;
          description = ''
            Install `zed-remote-open` and a fish `zed` function that, in an SSH
            session, opens its argument in the Zed of the workstation the session
            came from, and runs the local Zed otherwise.
          '';
        };

        receiver = {
          enable = lib.mkEnableOption "opening paths in this workstation's Zed from interactive SSH sessions";

          hosts = lib.mkOption {
            type = lib.types.nonEmptyListOf (lib.types.strMatching "!?[A-Za-z0-9.*?_-]+");
            default = [ "*" ];
            example = [
              "*"
              "!nas"
            ];
            description = ''
              ssh_config patterns, matched against the host as typed, of the hosts
              whose interactive sessions get the forward. Negate with `!` to exclude
              hosts that refuse StreamLocal forwarding (ssh then prints a warning on
              each login) or that should not be able to open Zed here.
            '';
          };

          remoteSocket = lib.mkOption {
            type = lib.types.strMatching "/[A-Za-z0-9._/%-]+";
            default = "/run/user/%i/zed-open-%L.sock";
            description = ''
              Socket path the server listens on. ssh expands `%i` to the local UID
              (assumed to match the remote one) and `%L` to this workstation's short
              hostname, so each workstation gets its own socket and several can be
              connected to one server at once. The runtime directory is private
              (0700) and created by pam_systemd at login. Where the server UID
              differs, the forward fails with a warning and the session works as
              before.
            '';
          };

          zedExecutable = lib.mkOption {
            type = lib.types.str;
            default = "/etc/profiles/per-user/${user.name}/bin/zeditor";
            description = ''
              Zed CLI to launch. The default is the Home Manager wrapped one, which has
              the configured language servers on its PATH.
            '';
          };

          logPaths = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Log the opened paths in the user journal.";
          };
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.sender.enable (mkUserHome {
          home.packages = [ package ];

          programs.fish.functions.zed = {
            description = "Open a path in the SSH client's Zed, or run the local Zed";
            body = ''
              if set -q SSH_CONNECTION[1]
                  zed-remote-open send -- $argv
              else if command -q zeditor
                  zeditor $argv
              else
                  echo 'zed: not in an SSH session and Zed is not installed here' >&2
                  return 127
              end
            '';
          };
        }))

        (lib.mkIf receiverEnabled (mkUserHome {
          systemd.user.sockets.zed-open = {
            Unit.Description = "Zed remote open socket";
            Socket = {
              ListenStream = "%t/zed-open/socket";
              Accept = true;
              SocketMode = "0600";
              DirectoryMode = "0700";
              RemoveOnStop = true;
              MaxConnections = 8;
            };
            Install.WantedBy = [ "sockets.target" ];
          };

          systemd.user.services."zed-open@" = {
            Unit.Description = "Handle a Zed remote open request";
            Service = {
              Type = "exec";
              # %i names the peer (its PID and UID); the peer is the local ssh.
              ExecStart =
                lib.escapeShellArgs (
                  [
                    exe
                    "receive"
                    "--zed"
                    rcfg.zedExecutable
                    "--systemd-run"
                    "${pkgs.systemd}/bin/systemd-run"
                  ]
                  ++ lib.optional rcfg.logPaths "--log-paths"
                )
                + " --peer %i";
              StandardInput = "socket";
              StandardOutput = "socket";
              StandardError = "journal";
              # Backstop; the handler bounds its own reads (5 s) and launch (5 s).
              RuntimeMaxSec = "12s";
              UMask = "0077";
              Environment = [ "LC_ALL=C.UTF-8" ];
            };
          };

          programs.ssh.settings.zed-remote-open = {
            header = matchHeader;
            # Remote listening socket first, local destination second.
            RemoteForward = "${rcfg.remoteSocket} /run/user/%i/zed-open/socket";
            PermitLocalCommand = true;
            # %r, %n and %p: user, host as typed and port, as ssh resolved them.
            LocalCommand = "${exe} register %r %n %p";
          };
        }))
      ];
    };
}
