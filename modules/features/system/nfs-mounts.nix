{
  flake.modules.nixos.nfs-mounts =
    { lib, config, ... }:
    let
      cfg = config.local.system.nfs-mounts;
    in
    {
      options.local.system.nfs-mounts = {
        enable = lib.mkEnableOption "NFS mounts";

        automount = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Include on-demand automounting and a 10-minute idle timeout in the default mount options; disable to mount at boot and keep mounted";
        };

        presets.nas = lib.mkEnableOption "standard NAS mounts (ssd, downloads, data, media, docker)";
        hosts = lib.mkOption {
          description = "Additional /etc/hosts entries, useful for pinning NFS server hostnames to IPv4 when IPv6 is also enabled";
          default = {
            "10.10.0.20" = [ "nas.local" ];
          };
          type = lib.types.attrsOf (lib.types.listOf lib.types.str);
        };

        mounts = lib.mkOption {
          description = "NFS Mount configs";
          default = { };
          type = lib.types.attrsOf (
            lib.types.submodule {
              freeformType = lib.types.attrs;
              options = {
                device = lib.mkOption {
                  type = lib.types.str;
                  default = null;
                  description = "NFS address and path";
                };

                fsType = lib.mkOption {
                  type = lib.types.str;
                  default = "nfs";
                  description = "Filesystem type";
                };

                options = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [
                    "nfsvers=4.1"
                    "rw"
                    "defaults"
                    "noatime"
                    "_netdev" # filesystem requires a network connection before it can be mounted
                    "soft" # return errors instead of hanging indefinitely when the server is unreachable
                    "timeo=50" # 5 second timeout (units are deciseconds)
                    "retrans=2" # retry twice then give up
                  ]
                  ++ lib.optionals cfg.automount [
                    "x-systemd.automount"
                    "noauto"
                    "x-systemd.idle-timeout=10min"
                  ];
                  description = "Default mount options";
                };
              };
            }
          );
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.presets.nas {
          local.system.nfs-mounts.mounts = {
            "/nas/ssd" = {
              device = lib.mkDefault "nas.local:/volume2/ssd";
            };
            "/nas/downloads" = {
              device = lib.mkDefault "nas.local:/volume1/downloads";
            };
            "/nas/data" = {
              device = lib.mkDefault "nas.local:/volume1/data";
            };
            "/nas/media" = {
              device = lib.mkDefault "nas.local:/volume1/media";
            };
            "/nas/docker" = {
              device = lib.mkDefault "nas.local:/volume2/docker";
            };
          };
        })
        (lib.mkIf cfg.enable {
          networking.hosts = cfg.hosts;
          fileSystems = lib.mapAttrs' (name: mountConfig: {
            inherit name;
            value = {
              inherit (mountConfig) device;
              inherit (mountConfig) fsType;
              inherit (mountConfig) options;
            };
          }) config.local.system.nfs-mounts.mounts;
        })
      ];
    };
}
