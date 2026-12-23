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
}
