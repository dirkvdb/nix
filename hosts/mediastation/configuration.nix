{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  beszelPort = config.services.beszel.hub.port;
  beszelUrl = "http://${config.services.homepage-dashboard.publicHostName}:${toString beszelPort}";
  beszelLocalUrl = "http://127.0.0.1:${toString beszelPort}";
  beszelAgentHost = "127.0.0.1";
  beszelAgentPort = 45876;
  beszelHubPublicKey = "/etc/beszel/hub.pub";
  beszelSystems = (pkgs.formats.yaml { }).generate "beszel-config.yml" {
    # Beszel removes systems that are not in this list.
    systems = [
      {
        name = "Mediastation";
        host = beszelAgentHost;
        port = beszelAgentPort;
      }
    ];
  };
  primaryHermes = config.home-manager.users.dirk.services.hermes-agent;
  secendaryHermes = rec {
    user = "aline";
    port = 9120;
    url = "http://hermes-aline.localhost:${toString port}";
  };

in
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/import.nix
    ../../modules/home/import.nix

    inputs.hermes-agent.nixosModules.default
    inputs.stylix.nixosModules.stylix
    inputs.nixos-hardware.nixosModules.common-cpu-intel
    inputs.nixos-hardware.nixosModules.common-pc-ssd
  ];

  config = {
    system.stateVersion = "26.05";

    stylix.enable = true;
    local.headless = true;

    hardware.graphics = {
      enable = true;

      extraPackages = with pkgs; [
        intel-media-driver
        libvdpau-va-gl
      ];
    };

    environment.systemPackages = [
      pkgs.dix # diffing snapshots
      pkgs.ghostty.terminfo
    ];

    # Intel GPU utilization uses PMU counters; avoid relaxing perf_event_paranoid globally.
    security.wrappers.btop = {
      source = "${pkgs.btop}/bin/btop";
      owner = "root";
      group = "wheel";
      permissions = "0750";
      capabilities = "cap_perfmon+ep";
    };

    home-manager.users.dirk.services.hermes-agent.settings.agent = {
      reasoning_overrides = {
        "qwen4-dflash2-35b-a3b-FLM" = "low";
      };
      # Both configured Hermes models are Qwen4; Hermes applies toolset exclusions instance-wide.
      disabled_toolsets = [ "code_execution" ];
    };

    users.users.${secendaryHermes.user} = {
      packages = [
        primaryHermes.package
        pkgs.python3
      ];
      openssh.authorizedKeys.keys = [
        "restrict,port-forwarding,pty ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICFx+H0HAgDLWboJtt+BqcQNax68HxHoJMP5DpyPRF6m aline-hermes-mediastation"
      ];
    };

    services.hermes-agent = {
      enable = true;
      inherit (primaryHermes) package;
      inherit (secendaryHermes) user;
      group = secendaryHermes.user;
      stateDir = "/var/lib/hermes-aline";
      backend.mode = "none";
      mcpServers = { };
      settings = {
        inherit (primaryHermes.settings) model fallback_providers agent;
        webapp = {
          enabled = true;
          host = "127.0.0.1";
          inherit (secendaryHermes) port;
          # An explicit hostname other than localhost makes Hermes require sign-in on loopback.
          public_url = secendaryHermes.url;
        };
      };
    };

    sops.secrets."hermes/secondary_webapp_username" = { };
    sops.secrets."hermes/secondary_webapp_password" = { };
    sops.templates."hermes-secondary-webapp-env" = {
      owner = "root";
      mode = "0400";
      restartUnits = [ "hermes-agent.service" ];
      content = ''
        HERMES_DASHBOARD_BASIC_AUTH_USERNAME=${config.sops.placeholder."hermes/secondary_webapp_username"}
        HERMES_DASHBOARD_BASIC_AUTH_PASSWORD=${config.sops.placeholder."hermes/secondary_webapp_password"}
      '';
    };

    systemd.services.hermes-agent = {
      after = lib.optional config.sops.useSystemdActivation "sops-install-secrets.service";
      requires = lib.optional config.sops.useSystemdActivation "sops-install-secrets.service";
      serviceConfig = {
        EnvironmentFile = config.sops.templates."hermes-secondary-webapp-env".path;
        InaccessiblePaths = [
          "-/home"
          "-/root"
          "-/run/secrets"
          "-/run/secrets.d"
        ];
      };
    };

    home-manager.users.dirk.xdg.configFile."btop".source = lib.mkForce (
      pkgs.writeTextDir "btop.conf" (
        lib.replaceStrings
          [
            ''shown_boxes = "mem cpu proc"''
            "cpu:1:default,proc:0:default"
            ''show_gpu_info = "Auto"''
          ]
          [
            ''shown_boxes = "mem cpu gpu0 proc"''
            "cpu:1:default,gpu0:0:default,proc:0:default"
            ''show_gpu_info = "On"''
          ]
          (builtins.readFile ../../modules/home/dotfiles/btop/btop.conf)
      )
    );

    virtualisation.podman.enable = true;
    systemd.units."podman-auto-update.timer".wantedBy = [ "timers.target" ];

    services.beszel = {
      hub = {
        enable = true;
        host = "0.0.0.0";
        environment.APP_URL = beszelUrl;
      };
      agent = {
        enable = true;
        environment = {
          KEY_FILE = beszelHubPublicKey;
          LISTEN = "${beszelAgentHost}:${toString beszelAgentPort}";
          DOCKER_HOST = "unix:///run/podman/podman.sock";
        };
      };
    };

    environment.etc."beszel/hub.pub".text = ''
      ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKfVxDThEZTQumrznJ+6XzC9HRRVxcqosSv068xw58m2
    '';

    # The module runs the database migrations first, creating beszel_data.
    systemd.services.beszel-hub.serviceConfig.ExecStartPre = lib.mkAfter [
      "${pkgs.coreutils}/bin/ln -sfnT ${beszelSystems} ${config.services.beszel.hub.dataDir}/beszel_data/config.yml"
    ];
    systemd.services.beszel-agent = {
      after = [
        "beszel-hub.service"
        "podman.socket"
      ];
      wants = [
        "beszel-hub.service"
        "podman.socket"
      ];

    };
    networking.firewall.allowedTCPPorts = [ beszelPort ];

    services.homepage-dashboard = {
      enable = true;
      listenPort = 8084;
      openFirewall = true;
      allowedHosts = "*";
      publicHostName = "mediastation.fritz.box";
      settings = {
        title = "Mediastation";
        description = "Service dashboard";
        target = "_self";
      };
      services = [
        {
          AI = [
            {
              "Secondary Hermes" = {
                href = secendaryHermes.url;
                description = "Separate Hermes Webapp (SSH tunnel required)";
                icon = "mdi:robot";
              };
            }
          ];
        }
        {
          Administration = [
            {
              Beszel = {
                href = beszelUrl;
                description = "Host and Podman monitoring";
                icon = "beszel";
                siteMonitor = beszelLocalUrl;
              };
            }
            {
              Homepage = {
                href = "http://${config.services.homepage-dashboard.publicHostName}:8084";
                description = "Dashboard status";
                icon = "homepage";
                siteMonitor = "http://127.0.0.1:8084";
              };
            }

          ];
        }
        {
          Storage = [
            {
              Synology = {
                href = "https://nas.local:5001";
                description = "Remote NFS storage";
                icon = "synology";
              };
            }
          ];
        }
        {
          "Arr" = [
            {
              Sonarr = {
                href = "http://sonarr.arr";
                description = "TV series management";
                icon = "sonarr";
                siteMonitor = "http://sonarr.arr";
              };
            }
            {
              Radarr = {
                href = "http://radarr.arr";
                description = "Movie management";
                icon = "radarr";
                siteMonitor = "http://radarr.arr";
              };
            }
            {
              Lidarr = {
                href = "http://lidarr.arr";
                description = "Music management";
                icon = "lidarr";
                siteMonitor = "http://lidarr.arr";
              };
            }
            {
              Prowlarr = {
                href = "http://prowlarr.arr";
                description = "Indexer management";
                icon = "prowlarr";
                siteMonitor = "http://prowlarr.arr";
              };
            }
            {
              Spottarr = {
                href = "http://${config.services.homepage-dashboard.publicHostName}:8383/";
                description = "Usenet and Spotnet indexer";
                icon = "mdi-magnify";
                siteMonitor = "http://127.0.0.1:8383/";
              };
            }
            {
              Bazarr = {
                href = "http://bazarr.arr";
                description = "Subtitle management";
                icon = "bazarr";
                siteMonitor = "http://bazarr.arr";
              };
            }
            {
              Seerr = {
                href = "http://seerr.arr";
                description = "Media requests";
                icon = "seerr";
                siteMonitor = "http://seerr.arr";
              };
            }
            {
              qBittorrent = {
                href = "http://qbittorrent.arr";
                description = "Torrent downloads";
                icon = "qbittorrent";
                siteMonitor = "http://qbittorrent.arr";
              };
            }
            {
              SABnzbd = {
                href = "http://sabnzbd.arr";
                description = "Usenet downloads";
                icon = "sabnzbd";
                siteMonitor = "http://sabnzbd.arr";
              };
            }
            {
              Jellyfin = {
                href = "http://jellyfin.arr";
                description = "Media streaming";
                icon = "jellyfin";
                siteMonitor = "http://jellyfin.arr";
              };
            }

          ];
        }
      ];
      widgets = [
        {
          resources = {
            label = "Host";
            disk = "/";
            uptime = true;
          };
        }
      ];
    };
    quadlets = {
      chromecast2mqtt.enable = true;
      daikin2mqtt.enable = true;
      dockhand = {
        enable = true;
        origin = "https://containers.hl.vandenboer.eu";
        stacksDirectory = "/nas/docker";
        mcp.enable = true;
      };
      easynews.enable = true;
      freshrss.enable = true;
      frigate.enable = true;
      homarr.enable = true;
      home-assistant.enable = false;
      lgtv2mqtt.enable = true;
      music-assistant.enable = true;
      spottarr.enable = true;
      stromer2mqtt.enable = true;
      tasmoadmin.enable = true;
    };

    local = {
      user = {
        enable = true;
        name = "dirk";
        home-manager.enable = true;

        shell.package = pkgs.fish;
      };

      theme.preset = "everforest";

      system = {
        cpu.cores = 4;

        nix = {
          ld.enable = true;
        };

        boot.systemd.enable = true;
        network = {
          enable = true;
          hostname = "mediastation";
          wakeOnLan = true;
          interface = "enp2s0";
          networkmanager = {
            enable = true;
          };
        };

        nfs-mounts = {
          enable = true;
          automount = false;
          mounts = {
            "/nas/docker".device = "nas.fritz.box:/volume2/docker";
            "/nas/data".device = "nas.fritz.box:/volume1/data";
            "/nas/media".device = "nas.fritz.box:/volume1/media";
            "/nas/downloads".device = "nas.fritz.box:/volume1/downloads";
          };
        };

        utils = {
          sysadmin = true;
        };
      };

      apps = {
        herdr.enable = true;
        mcp.dockhand.enable = true;
        sops.enable = true;
      };

      services = {
        fwupd.enable = true;
        hermes = {
          enable = true;
          mistral.enable = true;
          model = "qwen4-dflash2-35b-a3b-FLM";
          contextLength = 131072;
          fallbackModels = [ "Qwen4-35B-A3B" ];
          lanAddress = "10.10.0.23";
          publicUrl = "https://hermes.hl.vandenboer.eu";
          matrix = {
            enable = true;
            homeserver = "https://matrix.hl.vandenboer.eu";
            userId = "@hermes:mediastation.fritz.box";
            homeRoom = "!wImvChtRXfPULMyquIWMkNgFF7JSL8ZgrkXB8ceyMPI";
            allowedUsers = [ "@dirk:mediastation.fritz.box" ];
            e2ee.enable = true;
          };
        };
        matrix = {
          enable = true;
          serverName = "mediastation.fritz.box";
          listenAddress = "0.0.0.0";
          oidc.clientUrl = "https://matrix.hl.vandenboer.eu";
          registration.enable = true;
        };
        nixflix.enable = true;
        ssh = {
          enable = true;
          disablePasswordAuth = true;
        };
      };
    };
  };
}
