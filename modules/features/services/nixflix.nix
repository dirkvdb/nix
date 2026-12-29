{
  flake.modules.nixos.nixflix =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.services.nixflix;
      inherit (config.nixflix) mediaDir downloadsDir;
      qbittorrent = config.nixflix.torrentClients.qbittorrent;
      sabnzbd = config.nixflix.usenetClients.sabnzbd;
      jellyfin = config.nixflix.jellyfin;

      kidsRadarrProfile = "a73d60118f1945129bba86e3707c4c67";
      kidsSonarrFormat = "3443dc70085e4897af7cf1c05d281c2b";
      kidsQualityProfile =
        app:
        let
          radarr = app == "radarr";
          remux = resolution: {
            name = if radarr then "Remux-${resolution}" else "Bluray-${resolution} Remux";
          };
          web = resolution: {
            name = "WEB ${resolution}";
            qualities = [
              "WEBRip-${resolution}"
              "WEBDL-${resolution}"
            ];
          };
        in
        {
          name = "Kids";
          upgrade = {
            allowed = true;
            until_quality = "HDTV-1080p";
          };
          qualities = [
            {
              name = "Raw-HD";
              enabled = false;
            }
          ]
          ++ lib.optional radarr {
            name = "BR-DISK";
            enabled = false;
          }
          ++ [
            (remux "2160p")
            { name = "Bluray-2160p"; }
            (web "2160p")
            { name = "HDTV-2160p"; }
            (remux "1080p")
            { name = "Bluray-1080p"; }
            (web "1080p")
            { name = "HDTV-1080p"; }
            { name = "Bluray-720p"; }
            (web "720p")
            {
              name = "HDTV-720p";
              enabled = false;
            }
            { name = "Unknown"; }
          ];
        }
        // (
          if radarr then
            { trash_id = kidsRadarrProfile; }
          else
            {
              # Sonarr requires Dutch audio via a custom format rather than a profile language.
              min_format_score = 100;
              min_upgrade_format_score = 100;
              reset_unmatched_scores.enabled = true;
            }
        );

      kidsRecyclarrGuide = pkgs.linkFarm "recyclarr-kids-guide" {
        "metadata.json" = pkgs.writeText "metadata.json" (
          builtins.toJSON {
            json_paths = {
              radarr.quality_profiles = [ "radarr/profiles" ];
              sonarr.custom_formats = [ "sonarr/formats" ];
            };
          }
        );
        # Recyclarr 8.8.1 can set Radarr's language from a guide profile, not inline YAML.
        "radarr/profiles/kids.json" = pkgs.writeText "kids.json" (
          builtins.toJSON {
            trash_id = kidsRadarrProfile;
            name = "Kids";
            language = "Dutch";
            minUpgradeFormatScore = 1;
          }
        );
        "sonarr/formats/dutch-audio.json" = pkgs.writeText "dutch-audio.json" (
          builtins.toJSON {
            trash_id = kidsSonarrFormat;
            name = "Dutch Audio";
            specifications = [
              {
                name = "Dutch";
                implementation = "LanguageSpecification";
                negate = false;
                required = true;
                fields.value = 7; # Servarr's Dutch language ID.
              }
            ];
          }
        );
      };
      recyclarrSettings = (pkgs.formats.yaml { }).generate "recyclarr-settings.yml" {
        resource_providers = [
          {
            name = "local-kids";
            type = "trash-guides";
            path = toString kidsRecyclarrGuide;
          }
        ];
      };
      jellyfinUrl =
        "http://${jellyfin.connectionAddress}:${toString jellyfin.network.internalHttpPort}"
        + lib.optionalString (jellyfin.network.baseUrl != "") "/${jellyfin.network.baseUrl}";
      nasMounts = [
        mediaDir
        downloadsDir
      ];
      isNasPath = path: lib.any (mount: path == mount || lib.hasPrefix "${mount}/" path) nasMounts;
      unmanagedNasDirs = paths: lib.genAttrs (lib.filter isNasPath paths) (_: lib.mkForce { });
      # Mirrors how nixflix derives the per-category tmpfiles rules for SABnzbd.
      sabnzbdCategoryDirs =
        map (dir: if lib.hasPrefix "/" dir then dir else "${sabnzbd.settings.misc.complete_dir}/${dir}")
          (
            lib.filter (dir: dir != "") (
              map (category: lib.removeSuffix "*" category.dir) sabnzbd.settings.categories
            )
          );
    in
    {
      options.local.services.nixflix = {
        enable = lib.mkEnableOption "nixflix media server stack";
      };

      config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 80 ];

        assertions = map (mount: {
          assertion = lib.elem (config.fileSystems.${mount}.fsType or "") [
            "nfs"
            "nfs4"
          ];
          message = "Nixflix NAS directory ${mount} must be declared as an NFS filesystem.";
        }) nasMounts;

        # Ownership and modes on these exports belong to the NAS. Remove only the
        # remote directory rules; keep nixflix's local /var/lib and /run setup.
        systemd.tmpfiles.settings = {
          "10-nixflix" = unmanagedNasDirs nasMounts;
          "10-radarr" = unmanagedNasDirs config.nixflix.radarr.mediaDirs;
          "10-sonarr" = unmanagedNasDirs config.nixflix.sonarr.mediaDirs;
          "10-lidarr" = unmanagedNasDirs config.nixflix.lidarr.mediaDirs;
          "10-qbittorrent" = unmanagedNasDirs (
            [
              qbittorrent.downloadsDir
              qbittorrent.serverConfig.BitTorrent.Session.DefaultSavePath
            ]
            ++ lib.attrValues qbittorrent.categories
          );
          "10-sabnzbd" = unmanagedNasDirs (
            [
              sabnzbd.downloadsDir
              sabnzbd.settings.misc.download_dir
              sabnzbd.settings.misc.complete_dir
              sabnzbd.settings.misc.dirscan_dir
              sabnzbd.settings.misc.nzb_backup_dir
              sabnzbd.settings.misc.admin_dir
              sabnzbd.settings.misc.log_dir
            ]
            ++ sabnzbdCategoryDirs
          );
        };

        # Require the actual mounts even on manual service starts, rather than
        # allowing applications to write into the local mountpoint directories.
        systemd.services.nixflix-setup-dirs.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.radarr.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.sonarr.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.lidarr.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.prowlarr.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.prowlarr-indexers = lib.mkIf config.quadlets.easynews.enable {
          after = [ "podman-easynews.service" ];
          wants = [ "podman-easynews.service" ];
        };
        systemd.services.qbittorrent.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.sabnzbd.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.jellyfin.unitConfig.RequiresMountsFor = nasMounts;
        systemd.services.bazarr.unitConfig.RequiresMountsFor = nasMounts;

        # The Synology exports use GID 100 (users), not the local media GID 169.
        # Retain media as the primary group for local state and shared new files.
        systemd.services.radarr.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.sonarr.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.lidarr.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.qbittorrent.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.sabnzbd.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.jellyfin.serviceConfig.SupplementaryGroups = [ "users" ];
        systemd.services.bazarr.serviceConfig.SupplementaryGroups = [ "users" ];

        services.recyclarr.package = pkgs.recyclarr;
        systemd.services.recyclarr.serviceConfig.BindReadOnlyPaths = [
          "${recyclarrSettings}:/var/lib/recyclarr/settings.yml"
        ];
        services.sonarr.package = pkgs.sonarr;
        services.radarr.package = pkgs.radarr;
        services.lidarr.package = pkgs.lidarr;
        services.prowlarr.package = pkgs.prowlarr;

        services.jellyfin.package = pkgs.jellyfin;
        services.seerr.package = pkgs.jellyseerr;

        # On a fresh install, select the Jellyfin libraries and create the Dutch (nl)
        # default subtitle profile for movies and series in Bazarr. IDs are local to the install.
        services.bazarr = {
          enable = true;
          package = pkgs.bazarr;
          group = "media";
          settings = {
            general = {
              port = 6787;
              use_sonarr = true;
              use_radarr = true;
              use_jellyfin = true;
              enabled_providers = [
                "opensubtitlescom"
                "subdl"
              ];
            };
            auth.apikey._secret = config.sops.secrets."bazarr/api_key".path;
            sonarr = {
              ip = config.nixflix.sonarr.connectionAddress;
              port = config.nixflix.sonarr.config.hostConfig.port;
              apikey._secret = config.sops.secrets."sonarr/api_key".path;
            };
            radarr = {
              ip = config.nixflix.radarr.connectionAddress;
              port = config.nixflix.radarr.config.hostConfig.port;
              apikey._secret = config.sops.secrets."radarr/api_key".path;
            };
            jellyfin = {
              url = jellyfinUrl;
              apikey._secret = config.sops.secrets."jellyfin/api_key".path;
              update_movie_library = true;
              update_series_library = true;
            };
            opensubtitlescom = {
              username._secret = config.sops.secrets."bazarr/opensubtitles_username".path;
              password._secret = config.sops.secrets."bazarr/opensubtitles_password".path;
              use_hash = true;
              include_ai_translated = false;
              include_machine_translated = false;
            };
            subdl.api_key._secret = config.sops.secrets."bazarr/subdl_api_key".path;
          };
        };
        systemd.services.bazarr.after = [ "jellyfin-api-key.service" ];

        services.nginx.virtualHosts."bazarr.arr" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:${toString config.services.bazarr.settings.general.port}";
            recommendedProxySettings = true;
            proxyWebsockets = true;
            extraConfig = ''
              proxy_redirect off;
            '';
          };
        };

        services.nginx.virtualHosts."sabnzbd.arr".extraConfig = ''
          client_max_body_size 100M;
        '';

        # nixflix's mkVirtualHost defaults `proxyWebsockets` to false, which
        # breaks the SignalR connection the *arr UIs use for live updates
        # ("Could not connect to SignalR, UI won't update" health check).
        # Force WebSocket upgrade on each vhost.
        services.nginx.virtualHosts."sonarr.arr".locations."/".proxyWebsockets = lib.mkForce true;
        services.nginx.virtualHosts."radarr.arr".locations."/".proxyWebsockets = lib.mkForce true;
        services.nginx.virtualHosts."lidarr.arr".locations."/".proxyWebsockets = lib.mkForce true;
        services.nginx.virtualHosts."prowlarr.arr".locations."/".proxyWebsockets = lib.mkForce true;

        sops.secrets = {
          "vpn/nordvpn-be.conf" = { };
          "sonarr/api_key" = { };
          "radarr/api_key" = { };
          "bazarr/api_key" = { };
          "bazarr/opensubtitles_username" = { };
          "bazarr/opensubtitles_password" = { };
          "bazarr/subdl_api_key" = { };
          "prowlarr/api_key" = { };
          "jellyfin/api_key" = { };
          "arr/password" = { };
          "sabnzbd/api_key" = { };
          "sabnzbd/nzb_key" = { };
          "usenet/eweka/username" = { };
          "usenet/eweka/password" = { };
          "usenet/easynews/api_key" = lib.mkIf config.quadlets.easynews.enable {
            restartUnits = [ "prowlarr-indexers.service" ];
          };
          "lidarr/api_key" = { };
          "seerr/api_key" = { };
          "rutracker/username" = { };
          "rutracker/password" = { };
          "eztvl/username" = { };
          "eztvl/password" = { };
        };

        nixflix = {
          enable = true;
          theme = {
            enable = true;
            name = "nord";
          };

          vpn = {
            enable = true;
            wgConfFile = config.sops.secrets."vpn/nordvpn-be.conf".path;
            allowedIngress = [ "10.10.0.0/23" ];
          };

          mediaDir = "/nas/media";
          downloadsDir = "/nas/downloads";
          mediaUsers = [ "dirk" ];

          flaresolverr.enable = true;

          nginx = {
            enable = true;
            domain = "arr";
            addHostsEntries = false;
          };

          sonarr = {
            enable = true;
            config = {
              apiKey._secret = config.sops.secrets."sonarr/api_key".path;
              hostConfig.username = "arr";
              hostConfig.password._secret = config.sops.secrets."arr/password".path;
            };
          };

          radarr = {
            enable = true;
            config = {
              apiKey._secret = config.sops.secrets."radarr/api_key".path;
              hostConfig.username = "arr";
              hostConfig.password._secret = config.sops.secrets."arr/password".path;
            };
          };

          recyclarr = {
            enable = true;
            radarrQuality = "4K";
            sonarrQuality = "4K";
            config.radarr.radarr = {
              base_url = "http://127.0.0.1:7878";
              api_key._secret = config.sops.secrets."radarr/api_key".path;
              # Keep the SQP Streaming minimums and preferences without rejecting large releases.
              quality_definition = {
                type = "sqp-streaming";
                qualities =
                  map
                    (name: {
                      inherit name;
                      max = "unlimited";
                    })
                    [
                      "WEBDL-720p"
                      "WEBRip-720p"
                      "WEBDL-1080p"
                      "WEBRip-1080p"
                      "Bluray-720p"
                      "Bluray-1080p"
                      "WEBDL-2160p"
                      "WEBRip-2160p"
                      "Bluray-2160p"
                    ];
              };
              quality_profiles = [ (kidsQualityProfile "radarr") ];
            };
            config.sonarr.sonarr = {
              base_url = "http://127.0.0.1:8989";
              api_key._secret = config.sops.secrets."sonarr/api_key".path;
              custom_formats = [
                {
                  trash_ids = [ kidsSonarrFormat ];
                  assign_scores_to = [
                    {
                      name = "Kids";
                      score = 100;
                    }
                  ];
                }
              ];
              quality_profiles = [ (kidsQualityProfile "sonarr") ];
            };
          };

          lidarr = {
            enable = true;
            config = {
              apiKey._secret = config.sops.secrets."lidarr/api_key".path;
              hostConfig.username = "arr";
              hostConfig.password._secret = config.sops.secrets."arr/password".path;
            };
          };

          prowlarr = {
            enable = true;
            config = {
              apiKey._secret = config.sops.secrets."prowlarr/api_key".path;
              hostConfig.username = "arr";
              hostConfig.password._secret = config.sops.secrets."arr/password".path;
              indexers = [
                {
                  name = "RuTracker.org";
                  enable = true;
                  username._secret = config.sops.secrets."rutracker/username".path;
                  password._secret = config.sops.secrets."rutracker/password".path;
                  russianLetters = true;
                }
                {
                  name = "Generic Newznab";
                  enable = true;
                  redirect = true;
                  priority = 1;
                  baseUrl = "http://127.0.0.1:8383/newznab";
                }
                {
                  name = "BT.etree";
                  enable = true;
                  baseUrl = "https://bt.etree.org/";
                  tags = [ "flaresolverr" ];
                }
                {
                  name = "The Pirate Bay";
                  enable = true;
                  baseUrl = "https://thepiratebay.org/";
                }
                {
                  name = "MixtapeTorrent";
                  enable = true;
                  baseUrl = "http://www.mixtapetorrent.com/";
                }
                # {
                #   name = "EZTV";
                #   enable = true;
                #   baseUrl = "https://eztvx.to/";
                #   tags = [ "flaresolverr" ];
                # }
                # {
                #   name = "EZTVL";
                #   enable = true;
                #   baseUrl = "https://eztvx.to/";
                #   tags = [ "flaresolverr" ];
                #   username._secret = config.sops.secrets."eztvl/username".path;
                #   password._secret = config.sops.secrets."eztvl/password".path;
                # }
              ]
              ++ lib.optional config.quadlets.easynews.enable {
                name = "Easynews";
                schemaName = "Generic Newznab";
                enable = true;
                baseUrl = "http://127.0.0.1:8081";
                apiPath = "/api";
                apiKey._secret = config.sops.secrets."usenet/easynews/api_key".path;
                redirect = true; # Prowlarr requires redirects for Generic Newznab.
              };
            };
          };

          downloadarr = {
            qbittorrent.removeCompletedDownloads = true;
            sabnzbd.removeCompletedDownloads = true;
          };

          torrentClients.qbittorrent = {
            enable = true;
            password._secret = config.sops.secrets."arr/password".path;
            # Stop after the seeding limit so the Arr apps can clean up after import.
            serverConfig.BitTorrent.Session = {
              GlobalMaxSeedingMinutes = 60;
              ShareLimitAction = 0; # Stop
            };
            serverConfig.Preferences.WebUI.Locale = "nl";
            serverConfig.Preferences.WebUI.Username = config.local.user.name;
            serverConfig.Preferences.WebUI.Password_PBKDF2 = "@ByteArray(GOT/oxX4EohRRMf1FOoGAA==:nNroSP4qegzAps3jIK/qQsWAXuC/F7slljkkN4UdVbbFO6/O7QYPhi36ZBqqE/k8Ra9BWFCaxiLs0Yq5XqjFhg==)";
            serverConfig.Preferences.WebUI.AuthSubnetWhitelistEnabled = false;
          };

          usenetClients.sabnzbd = {
            enable = true;
            package = pkgs.sabnzbd;
            settings = {
              misc = {
                language = "nl";
                api_key._secret = config.sops.secrets."sabnzbd/api_key".path;
                nzb_key._secret = config.sops.secrets."sabnzbd/nzb_key".path;
              };
              servers = [
                {
                  name = "Eweka";
                  host = "news.eweka.nl";
                  port = 563;
                  username._secret = config.sops.secrets."usenet/eweka/username".path;
                  password._secret = config.sops.secrets."usenet/eweka/password".path;
                  connections = 20;
                  ssl = true;
                  priority = 0;
                  retention = 0;
                }
              ];
            };
          };

          seerr = {
            enable = true;
            package = pkgs.seerr;
            apiKey._secret = config.sops.secrets."seerr/api_key".path;
          };

          jellyfin = {
            enable = true;
            openFirewall = true;
            apiKey._secret = config.sops.secrets."jellyfin/api_key".path;
            system.uiCulture = "nl-NL";
            encoding = {
              enableHardwareEncoding = true;
              # Skylake's VA-API works without the unsupported modern QSV runtime.
              hardwareAccelerationType = "vaapi";
              vaapiDevice = "/dev/dri/renderD128";
              # HD 530 decodes HEVC Main (8-bit), but not Main 10 or VP9.
              enableDecodingColorDepth10Hevc = false;
              enableDecodingColorDepth10Vp9 = false;
              hardwareDecodingCodecs = [
                "h264"
                "hevc"
                "mpeg2video"
                "vc1"
              ];
            };
            users.dirk = {
              password._secret = config.sops.secrets."arr/password".path;
              policy.isAdministrator = true;
              mutable = false;
            };
          };
        };
      };
    };
}
