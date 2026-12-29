{
  flake.modules.generic.dev =
    {
      lib,
      config,
      pkgs,
      mkHome,
      llmAgentsPkgs,
      ...
    }:
    let
      cfg = config.local.system.dev;
      inherit (config.local) user;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless or false;
      vpnjumphostEnabled = config.local.services.vpnjumphost.enable or false;

    in
    {
      options.local.system.dev = {
        enable = lib.mkEnableOption "Developer-focused tooling (devenv, just, lazygit, etc.)";

        llmClis.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install the LLM coding agent CLIs (codex, copilot-cli).";
        };

        uncachedPackages.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install dev tools that aren't in the public binary cache and must be built locally";
        };

        devenv.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install devenv and its shell hook.";
        };
      };

      config = lib.mkIf cfg.enable (mkUserHome {
        home.packages =
          with pkgs;
          [
            serie
            binsider
            nixd
            sccache
            pixi
          ]
          ++ lib.optionals cfg.uncachedPackages.enable [ oweka ]
          ++ lib.optionals (!isHeadless) [
            tabulite
            ai-usagebar
          ]
          ++ lib.optionals (pkgs.stdenv.hostPlatform.isLinux && cfg.llmClis.enable) [
            llmAgentsPkgs.codex
            llmAgentsPkgs.copilot-cli
          ];

        # Devenv divides available cores by max-jobs by default. Give each build
        # the full CPU budget without running several full-width builds at once.
        # DEVENV_CORES must be set too: devenv 2.4 derives its default cores from
        # its *default* max-jobs (nproc/4), ignoring DEVENV_MAX_JOBS, which caps
        # builds at -j4 on a 20-core machine. 0 means "don't override", so Nix's
        # own `cores = 0` (all cores) applies.
        home.sessionVariables = lib.mkIf cfg.devenv.enable {
          DEVENV_MAX_JOBS = "1";
          DEVENV_CORES = "0";
        };

        programs.devenv = {
          enable = cfg.devenv.enable;
          settings.tui.statusline.enabled = false;
        };

        programs.lazygit = {
          enable = true;
        };

        # Use sccache to cache Rust builds
        home.file.".cargo/config.toml".text = ''
          [build]
          rustc-wrapper = "${pkgs.sccache}/bin/sccache"
        '';

        # Pixi configuration
        xdg.configFile."pixi/config.toml".text = ''
          [shell]
          change-ps1 = false
        ''
        + lib.optionalString vpnjumphostEnabled ''

          [proxy-config]
          http = "socks5h://127.0.0.1:1081"
          https = "socks5h://127.0.0.1:1081"
        '';

        xdg.configFile."ai-usagebar/config.toml" = lib.mkIf (!isHeadless) {
          text = ''
            [ui]
            primary = "copilot"

            [anthropic]
            enabled = false

            [openai]
            enabled = true

            [copilot]
            enabled = true

            [zai]
            enabled = false

            [openrouter]
            enabled = false

            [commandcode]
            enabled = false
          '';
        };
      });
    };

  flake.modules.nixos.dev =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.system.dev;
    in
    {
      config = lib.mkIf cfg.enable {
        services.udev.packages = [ pkgs.platformio-core.udev ];
        services.udev.extraRules = builtins.readFile ./99-arduino-opta.rules;
      };
    };
}
