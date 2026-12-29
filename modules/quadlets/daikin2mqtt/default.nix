{
  flake.modules.nixos.daikin2mqtt =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ ../homepage.nix ];

      options.quadlets.daikin2mqtt.enable = lib.mkEnableOption "the Daikin MQTT bridge Podman Quadlet";

      config = lib.mkIf config.quadlets.daikin2mqtt.enable {
        virtualisation.podman.enable = true;
        networking.firewall.allowedTCPPorts = [ 8076 ];

        services.homepage-dashboard.quadletEntries.Daikin = {
          href = "{{HOMEPAGE_VAR_DAIKIN_REDIRECT_URI}}";
          description = "Daikin cloud to MQTT bridge";
          icon = "mdi-air-conditioner";
          siteMonitor = "http://127.0.0.1:8076/api/health";
        };
        services.homepage-dashboard.environmentFiles = [ config.sops.templates."homepage-daikin-env".path ];

        systemd.services.homepage-dashboard = lib.mkIf config.sops.useSystemdActivation {
          requires = [ "sops-install-secrets.service" ];
          after = [ "sops-install-secrets.service" ];
        };

        systemd.packages = [
          (import ../generate-units.nix {
            inherit pkgs;
            podman = config.virtualisation.podman.package;
            name = "daikin2mqtt";
            serviceName = "podman-daikin2mqtt";
            text = config.environment.etc."containers/systemd/daikin2mqtt.container".text;
          })
        ];
        systemd.units."podman-daikin2mqtt.service".wantedBy = [ "multi-user.target" ];

        sops.secrets = {
          daikin_client_secret = { };
          daikin_oauth_callback = { };
          mqtt_user = { };
          mqtt_pass = { };
          "mqtt/cert".restartUnits = [ "podman-daikin2mqtt.service" ];
        };
        sops.templates."daikin2mqtt-env" = {
          mode = "0400";
          restartUnits = [ "podman-daikin2mqtt.service" ];
          content = ''
            DAIKIN_CLIENT_SECRET=${config.sops.placeholder.daikin_client_secret}
            DAIKIN_REDIRECT_URI=${config.sops.placeholder.daikin_oauth_callback}
            MQTT_USERNAME=${config.sops.placeholder.mqtt_user}
            MQTT_PASSWORD=${config.sops.placeholder.mqtt_pass}
          '';
        };
        sops.templates."homepage-daikin-env" = {
          mode = "0400";
          restartUnits = [ "homepage-dashboard.service" ];
          content = ''
            HOMEPAGE_VAR_DAIKIN_REDIRECT_URI=${config.sops.placeholder.daikin_oauth_callback}
          '';
        };

        environment.etc."containers/systemd/daikin2mqtt.container".text = ''
          [Unit]
          Description=Daikin cloud to MQTT bridge
          Wants=network-online.target
          After=${lib.optionalString config.sops.useSystemdActivation "sops-install-secrets.service "}network-online.target
          ${lib.optionalString config.sops.useSystemdActivation "Requires=sops-install-secrets.service"}
          RequiresMountsFor=/var/lib/daikin2mqtt

          [Container]
          Image=docker.io/dirkvdb/daikin2mqtt:latest
          AutoUpdate=registry
          ContainerName=daikin2mqtt
          ServiceName=podman-daikin2mqtt
          PublishPort=8076:8076
          HealthCmd=CMD /usr/local/bin/curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8076/api/health
          HealthInterval=300s
          HealthTimeout=10s
          HealthRetries=3
          HealthStartPeriod=60s
          Volume=${pkgs.pkgsStatic.curl}/bin/curl:/usr/local/bin/curl:ro
          Volume=/var/lib/daikin2mqtt/data:/data
          Volume=${config.sops.secrets."mqtt/cert".path}:/run/secrets/mqtt-ca.crt:ro

          EnvironmentFile=${config.sops.templates."daikin2mqtt-env".path}
          Environment=SECRETSPEC_PROVIDER=env
          Environment=DAIKIN_CLIENT_ID=1m6p4D6Wzyu9VHBpo16EJd8i
          Environment=DAIKIN_DATA_DIR=/data
          Environment=DAIKIN_HASS_DISCOVERY=true
          Environment=DAIKIN_WEB_LISTEN=0.0.0.0:8076

          Environment=DAIKIN_MQTT_ADDRESS=mqtt.lan
          Environment=DAIKIN_MQTT_PORT=8883
          Environment=DAIKIN_MQTT_CA_CERT=/run/secrets/mqtt-ca.crt
          StopTimeout=60

          [Service]
          Restart=always
          RestartSec=5
          TimeoutStartSec=900
          TimeoutStopSec=90
          StateDirectory=daikin2mqtt
          StateDirectoryMode=0700
          UMask=0077
          ExecStartPre=${pkgs.coreutils}/bin/install -d -m 0700 /var/lib/daikin2mqtt/data

          [Install]
          WantedBy=multi-user.target
        '';
      };
    };
}
