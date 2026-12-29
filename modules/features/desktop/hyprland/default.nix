{
  flake.modules.generic.hyprland =
    {
      pkgs,
      config,
      lib,
      inputs,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      inherit (config.local) theme;
      inherit (config.lib.stylix) colors;
      isLinux = pkgs.stdenv.hostPlatform.isLinux;

      isDesktop = config.local.desktop.enable;
      isHyprlandEnabled = config.local.desktop.hyprland.enable or false;
      isWaybarEnabled = config.local.desktop.waybar.enable or false;
      isNoctaliaEnabled = config.local.desktop.noctalia.enable or false;
      isFleaEnabled = config.local.apps.flea.enable or false;
      isHyprmoncfgEnabled = config.local.services.hyprmoncfg.enable or false;
      sopsEnabled = config.local.apps.sops.enable or false;
      devWorkspaceGapSize = config.local.desktop.hyprland.devWorkspaceGapSize or 0;
      mkUserHome = mkHome user.name;

      # Border colors used in general and group config sections
      activeBorderColor = "rgb(${lib.strings.removePrefix "#" theme.uiAccentColor})";
      inactiveBorderColor = "rgba(${lib.strings.removePrefix "#" colors.base04}aa)";

      # Auto-start applications launched via hl.on("hyprland.start", ...)
      startupCommands = [
        config.local.desktop.hyprland.polkitAgentCommand
        "wl-paste --watch --primary wl-copy"
        # NOTE: must be "regular" (not "both"). Persisting the PRIMARY
        # selection causes wl-clip-persist to instantly reclaim ownership of it
        # whenever a GTK app creates a text selection (mouse-drag or
        # Shift+Arrow), which makes GTK immediately clear the visible
        # highlight since GtkText/GtkEntry ties selection rendering to actually
        # owning the Wayland PRIMARY selection. Known upstream bug, unresolved:
        # https://github.com/Linus789/wl-clip-persist/issues/3
        "wl-clip-persist --clipboard regular"
        # xdg-desktop-portal frequently fails to wire up OpenURI <-> AppChooser
        # to the -gtk/-hyprland backends on first start, so xdg-open (used by
        # Zed and others to open links) silently no-ops until the service is
        # restarted. Known upstream bug, unresolved:
        # https://github.com/NixOS/nixpkgs/issues/532476
        "sh -c 'sleep 5 && systemctl --user restart xdg-desktop-portal.service'"
      ]
      ++ lib.optionals config.local.services.sunshine.enable [
        "hyprctl output create headless SUNSHINE && systemctl --user restart sunshine.service"
      ];
    in
    {
      imports = [ ./_helpers/bindings.nix ];

      config = lib.mkIf (isLinux && isDesktop && isHyprlandEnabled) (mkUserHome {
        stylix.targets.hyprland.enable = false;

        # Route terminal launches without overriding Super+Shift+D's current-workspace launch.
        programs.fish.functions.zeditor = lib.mkIf config.local.apps.zed.enable ''
          if status is-interactive; and set -q HYPRLAND_INSTANCE_SIGNATURE[1]
              for arg in $argv
                  switch $arg
                      case --
                          break
                      case -h --help -v --version --completions '--completions=*' --debug-state --system-specs
                          command zeditor $argv
                          return $status
                  end
              end
              hyprctl -q dispatch 'hl.dsp.focus({ workspace = 3 })'
          end
          command zeditor $argv
        '';

        xdg.configFile."hypr/settings.lua".source = ./settings.lua;
        xdg.configFile."hypr/bindings.lua".source = ./bindings.lua;
        xdg.configFile."hypr/workspace-overview.lua".text =
          if isNoctaliaEnabled then
            ''
              return function()
                hl.exec_cmd("noctalia msg panel-toggle omerfuyar/overview:center")
              end
            ''
          else
            ''
              return function()
                if hl.plugin.overview then
                  hl.plugin.overview.toggle()
                end
              end
            '';

        xdg.configFile."hypr/hyprland.lua".force = true;

        # Ensure hyprmoncfg-monitors.lua exists so the dofile() below doesn't fail
        # before hyprmoncfg has ever applied a profile and created the real file.
        # Must be a regular file (not a store symlink) so hyprmoncfg can overwrite it.
        home.activation.ensureHyprmoncfgMonitorsLua = lib.mkIf isHyprmoncfgEnabled (
          inputs.home-manager.lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            if [ ! -f "$HOME/.config/hypr/hyprmoncfg-monitors.lua" ]; then
              mkdir -p "$HOME/.config/hypr"
              echo '-- Placeholder; hyprmoncfg will overwrite this.' > "$HOME/.config/hypr/hyprmoncfg-monitors.lua"
            fi
          ''
        );

        # Enable XDG portal for screen sharing, file pickers, etc.
        xdg.portal = {
          enable = true;
          xdgOpenUsePortal = true;
          extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
          config.common = {
            default = [
              "hyprland"
              "gtk"
            ];
          }
          // lib.optionalAttrs isFleaEnabled {
            "org.freedesktop.impl.portal.FileChooser" = "flea";
          };
        };

        home.sessionVariables = {
          NIXOS_OZONE_WL = "1";
        }
        // lib.optionalAttrs sopsEnabled {
          COPILOT_GITHUB_TOKEN = config.sops.placeholder.copilot_github_token;
        };

        # Set via environment.d so systemd user services (uwsm app, Walker/elephant)
        # inherit the same Wayland and scaling variables as terminal-launched apps.
        systemd.user.sessionVariables = {
          XDG_SESSION_TYPE = "wayland";
          XDG_CURRENT_DESKTOP = "Hyprland";
          XDG_SESSION_DESKTOP = "Hyprland";
          GDK_BACKEND = "wayland,x11,*";
          QT_QPA_PLATFORM = "wayland;xcb";
          SDL_VIDEODRIVER = "wayland";
          MOZ_ENABLE_WAYLAND = "1";
          ELECTRON_OZONE_PLATFORM_HINT = "wayland";
          OZONE_PLATFORM = "wayland";
        };

        wayland.windowManager.hyprland = {
          enable = true;

          portalPackage = pkgs.xdg-desktop-portal-hyprland;
          plugins = lib.optional (!isNoctaliaEnabled) pkgs.hyprlandPlugins.hyprspace;

          extraConfig = ''
            require("settings")
            require("bindings")
            ${lib.optionalString isWaybarEnabled ''require("bindings-waybar")''}
            ${lib.optionalString isNoctaliaEnabled ''require("bindings-noctalia")''}
            ${lib.optionalString (devWorkspaceGapSize > 0) ''
              hl.workspace_rule({ workspace = "3", gaps_in = 0, gaps_out = ${toString devWorkspaceGapSize} })
            ''}
            ${lib.optionalString isHyprmoncfgEnabled ''
              -- Added by hyprmoncfg: its generated monitor rules load last, so nothing before this can override the applied layout.
              -- Statically included here (rather than left to hyprmoncfg to inject) because
              -- hyprmoncfg's own auto-rewrite of this file is patched out; see pkgs/hyprmoncfg.
              dofile((os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua")
            ''}
          '';

          # Session target management is handled by UWSM; the home-manager
          # built-in exec-once (env import + target activation) is not needed.
          systemd.enable = false;

          settings = {
            # Auto-start applications
            on = [
              {
                _args = [
                  "hyprland.start"
                  (lib.generators.mkLuaInline ''
                    function()
                      ${lib.concatMapStringsSep "\n    " (
                        cmd: "hl.exec_cmd(${lib.generators.toLua { } cmd})"
                      ) startupCommands}
                    end'')
                ];
              }
            ];

            # Monitor configuration: host-specific + catch-all for any connected display
            monitor = config.local.desktop.monitors ++ [
              {
                output = "";
                mode = "preferred";
                position = "auto";
                scale = toString (config.local.desktop.displayScale or 1.75);
              }
            ];

            # Theme-dependent config (border colors)
            config = {

              general.col = {
                active_border = activeBorderColor;
                inactive_border = inactiveBorderColor;
              };
              group.col = {
                border_active = activeBorderColor;
              };
            };
          };
        };
      });
    };

  flake.modules.nixos.hyprland =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.local.desktop.hyprland;
    in
    {
      options.local.desktop.hyprland = {
        enable = lib.mkEnableOption "Enable hyprland desktop environment";

        polkitAgentCommand = lib.mkOption {
          type = lib.types.str;
          default = "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
          defaultText = lib.literalExpression ''"''${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent"'';
          description = "Polkit authentication agent command to start with Hyprland.";
        };

        devWorkspaceGapSize = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 0;
          description = ''
            External gap size (`gaps_out`) for workspace 3, used by hosts
            that need a display-scaling workaround. A value of 0 disables
            the override, leaving workspace 3 with zero outer and internal
            gaps. Other workspaces retain the global gap settings.
          '';
        };
      };

      config = lib.mkIf cfg.enable {

        programs.hyprland = {
          enable = true;
          xwayland.enable = true;
          withUWSM = true;
        };

        # Hyprland-specific packages
        environment.systemPackages = with pkgs; [
          grim # used by the Hyprland screenshot portal
          hyprpolkitagent
          pyprland
          hyprlang
          hyprpicker

          hyprcursor
          mesa
          nwg-displays
          kiri # one-shot screenshot capture and annotation
          slurp # used by the screenshot portal and screen recorder
          wf-recorder # screen recording for Wayland

          hyprland-qt-support
          hyprshutdown
          wl-clipboard
          wl-clip-persist # Keep clipboard alive after source app closes
        ];

        home-manager.users.${config.local.user.name} =
          { config, lib, ... }:
          let
            pictures =
              if config.xdg.userDirs.pictures == null then
                "${config.home.homeDirectory}/pictures"
              else
                config.xdg.userDirs.pictures;
            settings = (pkgs.formats.json { }).generate "kiri-settings.json" {
              save_folder = "${pictures}/Screenshots";
              # Allow the Hyprland bindings to invoke --capture without an extra Kiri prompt.
              automation = true;
              auto_update = false;
              styles.Spotlight = {
                color = 8215551;
                size = 3.5;
                variant = 1;
              };
            };
            mergeSettings = pkgs.writeShellApplication {
              name = "kiri-merge-settings";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.jq
              ];
              text = ''
                target="$1"
                mkdir -p -- "$(dirname -- "$target")"
                temporary="$(mktemp -- "$target.XXXXXX")"
                trap 'rm -f -- "$temporary"' EXIT

                if [ -e "$target" ]; then
                  jq --slurp --slurpfile settings ${settings} '
                    if length != 1 or (.[0] | type) != "object" then
                      error("Kiri settings must contain one JSON object")
                    else
                      .[0] as $current | $current * $settings[0] | select(. != $current)
                    end
                  ' "$target" > "$temporary"
                else
                  cat ${settings} > "$temporary"
                fi

                if [ -s "$temporary" ]; then
                  mv -fT -- "$temporary" "$target"
                fi
              '';
            };
          in
          {
            # Kiri writes its settings in place, so don't link the file into the store.
            home.activation.kiriSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
              run ${lib.getExe mergeSettings} ${lib.escapeShellArg "${config.xdg.configHome}/kiri/settings.json"}
            '';
          };
      };
    };
}
