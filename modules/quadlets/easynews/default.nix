{
  flake.modules.nixos.easynews =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.quadlets.easynews.enable = lib.mkEnableOption "the Easynews Newznab bridge Podman Quadlet";

      config = lib.mkIf config.quadlets.easynews.enable {
        virtualisation.podman.enable = true;

        systemd.packages = [
          (import ../generate-units.nix {
            inherit pkgs;
            podman = config.virtualisation.podman.package;
            name = "easynews";
            serviceName = "podman-easynews";
            text = config.environment.etc."containers/systemd/easynews.container".text;
          })
        ];
        systemd.units."podman-easynews.service".wantedBy = [ "multi-user.target" ];

        sops.secrets = {
          "usenet/easynews/username" = { };
          "usenet/easynews/password" = { };
          "usenet/easynews/api_key" = { };
        };
        sops.templates."easynews-env" = {
          mode = "0400";
          restartUnits = [ "podman-easynews.service" ];
          content = ''
            EASYNEWS_USER=${config.sops.placeholder."usenet/easynews/username"}
            EASYNEWS_PASS=${config.sops.placeholder."usenet/easynews/password"}
            NEWZNAB_APIKEY=${config.sops.placeholder."usenet/easynews/api_key"}
          '';
        };

        environment.etc."containers/systemd/easynews.container".text = ''
          [Unit]
          Description=Easynews Newznab bridge
          Wants=network-online.target
          After=${lib.optionalString config.sops.useSystemdActivation "sops-install-secrets.service "}network-online.target
          ${lib.optionalString config.sops.useSystemdActivation "Requires=sops-install-secrets.service"}

          [Container]
          Image=ghcr.io/sanket9225/easynews_as_indexer:latest
          AutoUpdate=registry
          ContainerName=easynews
          ServiceName=podman-easynews
          # Prowlarr is a host service, not a member of the Podman network.
          PublishPort=127.0.0.1:8081:8081
          EnvironmentFile=${config.sops.templates."easynews-env".path}
          Environment=PORT=8081
          Environment=STRICT_MATCHING=1
          Notify=healthy
          HealthCmd=python -c 'import os, urllib.request as u, xml.etree.ElementTree as x; r = u.Request("http://127.0.0.1:8081/api?t=caps", headers={"X-Api-Key": os.environ["NEWZNAB_APIKEY"]}); assert x.parse(u.urlopen(r, timeout=4)).getroot().tag == "caps"'
          HealthInterval=30s
          HealthStartPeriod=30s
          HealthTimeout=5s
          HealthOnFailure=kill

          [Service]
          Restart=always
          RestartSec=5
          TimeoutStartSec=900

          [Install]
          WantedBy=multi-user.target
        '';
      };
    };
}
