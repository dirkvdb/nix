{
  flake.modules.nixos.firecrawl =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.quadlets.firecrawl;
      port = 3002;
      dbEnv = "/var/lib/firecrawl/postgres.env";
      prepareDatabase = pkgs.writeShellScript "firecrawl-prepare-database" ''
        set -eu
        umask 077
        if [ ! -s ${dbEnv} ]; then
          password="$(${lib.getExe pkgs.openssl} rand -hex 32)"
          printf 'POSTGRES_PASSWORD=%s\n' "$password" > ${dbEnv}.tmp
          ${pkgs.coreutils}/bin/mv ${dbEnv}.tmp ${dbEnv}
        fi
      '';

      container =
        {
          name,
          description,
          image,
          dependencies ? [ ],
          settings ? "",
          service ? "",
        }:
        let
          deps = lib.concatMapStringsSep " " (dep: "firecrawl-${dep}.service") dependencies;
        in
        ''
          [Unit]
          Description=${description}
          ${lib.optionalString (deps != "") ''
            Wants=${deps}
            After=${deps}
          ''}

          [Container]
          Image=${image}
          ContainerName=${name}
          Network=firecrawl.network
          ${settings}

          [Service]
          Restart=always
          RestartSec=5
          TimeoutStartSec=900
          ${service}
        '';

      units = {
        "firecrawl.network" = ''
          [Network]
          Options=isolate=true
        '';
        # Leave the original, interrupted initdb volume intact.
        "firecrawl-postgres.volume" = ''
          [Volume]
          VolumeName=firecrawl-nuq-postgres
        '';

        # Pin the official API, Playwright and NuQ images together instead of following floating tags.
        "firecrawl.container" = container {
          name = "firecrawl";
          description = "Firecrawl scraping API";
          image = "ghcr.io/firecrawl/firecrawl@sha256:7230a10f67b89ddd6455c2495b152c82eb77d19d9133a315379f77996a2018b6";
          dependencies = [
            "playwright"
            "postgres"
            "rabbitmq"
            "redis"
          ];
          settings = ''
            PublishPort=127.0.0.1:${toString port}:${toString port}
            EnvironmentFile=${dbEnv}
            Environment=HOST=0.0.0.0 PORT=${toString port} ENV=local USE_DB_AUTHENTICATION=false
            Environment=POSTGRES_HOST=firecrawl-postgres POSTGRES_PORT=5432 POSTGRES_USER=postgres POSTGRES_DB=postgres
            Environment=REDIS_URL=redis://firecrawl-redis:6379 REDIS_RATE_LIMIT_URL=redis://firecrawl-redis:6379
            Environment=NUQ_RABBITMQ_URL=amqp://firecrawl-rabbitmq:5672
            Environment=PLAYWRIGHT_MICROSERVICE_URL=http://firecrawl-playwright:3000/scrape
            Environment=WORKER_PORT=3005 HARNESS_STARTUP_TIMEOUT_MS=120000
            Environment=NUM_WORKERS_PER_QUEUE=2 CRAWL_CONCURRENT_REQUESTS=2 MAX_CONCURRENT_JOBS=2 BROWSER_POOL_SIZE=2
            Ulimit=nofile=65535:65535
            HealthCmd=curl -fsS http://127.0.0.1:${toString port}/
            HealthInterval=10s
            HealthStartPeriod=120s
            HealthOnFailure=kill
            Notify=healthy
            NoNewPrivileges=true
          '';
        };
        "firecrawl-playwright.container" = container {
          name = "firecrawl-playwright";
          description = "Firecrawl Playwright renderer";
          image = "ghcr.io/firecrawl/playwright-service@sha256:937fd57c1f093a2117d40ce0493bee4c9743ecc37f79564653b67425750903d6";
          settings = ''
            Environment=PORT=3000 MAX_CONCURRENT_PAGES=2 BLOCK_MEDIA=true
            NoNewPrivileges=true
            DropCapability=all
            ShmSize=256m
            Tmpfs=/tmp/.cache:noexec,nosuid,size=1g
          '';
        };
        "firecrawl-postgres.container" = container {
          name = "firecrawl-postgres";
          description = "Firecrawl NuQ PostgreSQL queue";
          image = "ghcr.io/firecrawl/nuq-postgres@sha256:0ffb5652a94d54149a4bb2b1947b54b46aa5ec392f6516169df970a7fd65ff88";
          settings = ''
            EnvironmentFile=${dbEnv}
            Environment=POSTGRES_USER=postgres POSTGRES_DB=postgres
            Volume=firecrawl-postgres.volume:/var/lib/postgresql/data
            HealthCmd=pg_isready -h 127.0.0.1 -U postgres -d postgres && psql -U postgres -d postgres -Atqc "SELECT to_regclass('nuq.queue_scrape') IS NOT NULL" | grep -qx t
            HealthInterval=5s
            HealthStartPeriod=600s
            HealthOnFailure=kill
            Notify=healthy
          '';
          service = ''
            StateDirectory=firecrawl
            StateDirectoryMode=0700
            ExecStartPre=${prepareDatabase}
          '';
        };
        "firecrawl-rabbitmq.container" = container {
          name = "firecrawl-rabbitmq";
          description = "Firecrawl RabbitMQ broker";
          image = "docker.io/library/rabbitmq:3-management";
          # The CLI probe can race the broker to create the Erlang cookie as root.
          settings = ''
            HealthCmd=bash -c 'exec 3<>/dev/tcp/127.0.0.1/5672'
            HealthInterval=5s
            HealthStartPeriod=120s
            HealthOnFailure=kill
            Notify=healthy
          '';
        };
        "firecrawl-redis.container" = container {
          name = "firecrawl-redis";
          description = "Firecrawl Redis cache";
          image = "docker.io/library/redis:alpine";
          settings = ''
            Exec=redis-server --bind 0.0.0.0
            HealthCmd=redis-cli ping
            HealthInterval=5s
            HealthOnFailure=kill
            Notify=healthy
          '';
        };
      };
    in
    {
      imports = [ ../homepage.nix ];

      options.quadlets.firecrawl = {
        enable = lib.mkEnableOption "the local Firecrawl Podman Quadlet stack";
        url = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "http://127.0.0.1:${toString port}";
          description = "Host-local Firecrawl API endpoint.";
        };
      };

      config = lib.mkIf cfg.enable {
        virtualisation.podman.enable = true;

        environment.etc = lib.mapAttrs' (
          name: text: lib.nameValuePair "containers/systemd/${name}" { inherit text; }
        ) units;
        systemd.packages = [
          (import ../generate-units.nix {
            inherit pkgs units;
            podman = config.virtualisation.podman.package;
            name = "firecrawl";
          })
        ];
        systemd.units."firecrawl.service".wantedBy = [ "multi-user.target" ];

        services.homepage-dashboard.quadletEntries.Firecrawl = {
          href = "${cfg.url}/";
          description = "Web scraping API for Hermes (SSH tunnel required off-host)";
          icon = "mdi-fire";
          siteMonitor = "${cfg.url}/";
        };
      };
    };
}
