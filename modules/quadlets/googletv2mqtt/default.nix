{
  flake.modules.nixos.googletv2mqtt =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.quadlets.googletv2mqtt;
      webPort = 8088;
      webUrl = "http://127.0.0.1:${toString webPort}";
    in
    {
      imports = [ ../homepage.nix ];

      options.quadlets.googletv2mqtt = {
        enable = lib.mkEnableOption "the Google TV MQTT bridge Podman Quadlet";
        tvHost = lib.mkOption {
          type = lib.types.str;
          description = "Hostname or IP address of the Google TV to control.";
        };
      };

      config = lib.mkIf cfg.enable {
        virtualisation.podman.enable = true;

        services.homepage-dashboard.quadletEntries."Google TV" = {
          href = "${webUrl}/";
          description = "Google TV MQTT bridge and pairing (SSH tunnel required for remote access)";
          icon = "mdi-television";
          siteMonitor = "${webUrl}/api/status";
        };

        systemd.packages = [
          (import ../generate-units.nix {
            inherit pkgs;
            podman = config.virtualisation.podman.package;
            name = "googletv2mqtt";
            serviceName = "podman-googletv2mqtt";
            text = config.environment.etc."containers/systemd/googletv2mqtt.container".text;
          })
        ];
        systemd.units."podman-googletv2mqtt.service".wantedBy = [ "multi-user.target" ];

        sops.secrets = {
          mqtt_user = { };
          mqtt_pass = { };
          "mqtt/cert".restartUnits = [ "podman-googletv2mqtt.service" ];
        };
        sops.templates."googletv2mqtt-env" = {
          mode = "0400";
          restartUnits = [ "podman-googletv2mqtt.service" ];
          content = ''
            MQTT_USERNAME=${config.sops.placeholder.mqtt_user}
            MQTT_PASSWORD=${config.sops.placeholder.mqtt_pass}
          '';
        };

        environment.etc."containers/systemd/googletv2mqtt.container".text = ''
          [Unit]
          Description=Google TV to MQTT bridge
          Wants=network-online.target
          After=${lib.optionalString config.sops.useSystemdActivation "sops-install-secrets.service "}network-online.target
          ${lib.optionalString config.sops.useSystemdActivation "Requires=sops-install-secrets.service"}
          RequiresMountsFor=/var/lib/googletv2mqtt

          [Container]
          Image=docker.io/dirkvdb/googletv2mqtt:main
          AutoUpdate=registry
          ContainerName=googletv2mqtt
          ServiceName=podman-googletv2mqtt
          PublishPort=127.0.0.1:${toString webPort}:8080
          HealthCmd=CMD /bin/busybox wget -q -O /dev/null http://127.0.0.1:8080/api/status
          HealthInterval=300s
          HealthTimeout=10s
          HealthRetries=3
          HealthStartPeriod=60s
          Volume=/var/lib/googletv2mqtt/data:/data
          Volume=/run/googletv2mqtt/mqtt-ca.crt:/run/secrets/mqtt-ca.crt:ro

          EnvironmentFile=${config.sops.templates."googletv2mqtt-env".path}
          Environment=SECRETSPEC_PROVIDER=env
          Environment=G2M_TV_HOST=${cfg.tvHost}
          Environment=G2M_HASS_DISCOVERY=false
          Environment=G2M_MQTT_ADDRESS=mqtt.lan
          Environment=G2M_MQTT_PORT=8883
          Environment=G2M_MQTT_CA_CERT=/run/secrets/mqtt-ca.crt
          StopTimeout=60

          [Service]
          Restart=always
          RestartSec=5
          TimeoutStartSec=900
          TimeoutStopSec=90
          StateDirectory=googletv2mqtt
          StateDirectoryMode=0700
          RuntimeDirectory=googletv2mqtt
          RuntimeDirectoryMode=0700
          UMask=0077
          # The image runs as UID 10001, which must own the pairing directory and be able to read the CA.
          ExecStartPre=${pkgs.coreutils}/bin/install -d -m 0700 -o 10001 /var/lib/googletv2mqtt/data
          ExecStartPre=${pkgs.coreutils}/bin/install -m 0444 ${
            config.sops.secrets."mqtt/cert".path
          } /run/googletv2mqtt/mqtt-ca.crt

          [Install]
          WantedBy=multi-user.target
        '';
      };
    };
}
