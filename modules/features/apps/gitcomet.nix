{
  flake.modules.generic.gitcomet =
    {
      config,
      lib,
      pkgs,

      mkHome,
      ...
    }:
    let
      cfg = config.local.apps.gitcomet;
      jsonFormat = pkgs.formats.json { };
      themeFamily = builtins.fromJSON (builtins.readFile ../../../configs/themes/charcoal-grove.json);
      theme = jsonFormat.generate "gitcomet-charcoal-grove.json" (
        import ../../../configs/themes/zed-to-gitcomet.nix themeFamily
      );
      settings = jsonFormat.generate "gitcomet-default-settings.json" (
        builtins.fromJSON (builtins.readFile ./gitcomet/defaults.json)
        // {
          ui_font_family = config.stylix.fonts.sansSerif.name;
          editor_font_family = config.stylix.fonts.monospace.name;
          external_code_editor = {
            kind = "detected";
            id = "zed";
            path = "/etc/profiles/per-user/${config.local.user.name}/bin/zeditor";
          };
        }
      );
      mergeSettings = pkgs.writeShellApplication {
        name = "gitcomet-merge-settings";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          session="$1"
          if [ -L "$session" ]; then
            exit 0
          fi

          mkdir -p "$(dirname "$session")"
          if [ ! -e "$session" ]; then
            install -m 600 -T ${settings} "$session"
            exit 0
          fi

          temporary="$(mktemp "$session.XXXXXX")"
          trap 'rm -f -- "$temporary"' EXIT
          # The seed also contains initial state; only overlay preferences on an existing session.
          jq --slurp --slurpfile defaults ${settings} '
            if length != 1 or (.[0] | type) != "object" then
              error("GitComet session must contain a single JSON object")
            else
              .[0] as $session
              | $session + ($defaults[0] | del(.version, .open_repos, .sidebar_collapsed, .survey_prompt))
              | select(. != $session)
            end
          ' "$session" > "$temporary"
          if [ -s "$temporary" ]; then
            mv -fT -- "$temporary" "$session"
          fi
        '';
      };
      inherit (pkgs) gitcomet;
      package =
        if pkgs.stdenv.hostPlatform.isLinux then
          pkgs.symlinkJoin {
            name = "gitcomet-${gitcomet.version}";
            paths = [ gitcomet ];
            nativeBuildInputs = [ pkgs.makeWrapper ];
            postBuild = ''
              wrapProgram "$out/bin/gitcomet" --set GITCOMET_NO_DESKTOP_INSTALL 1
            '';
          }
        else
          gitcomet;
    in
    {
      options.local.apps.gitcomet = {
        enable = lib.mkEnableOption "GitComet Desktop" // {
          default = config.local.system.utils.dev && (config.local.desktop.enable or false);
        };

      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          { environment.systemPackages = [ package ]; }
          (mkHome config.local.user.name (
            { config, lib, ... }:
            let
              appDir =
                if pkgs.stdenv.hostPlatform.isDarwin then
                  "${config.home.homeDirectory}/Library/Application Support/gitcomet"
                else
                  "${config.xdg.dataHome}/gitcomet";
              stateDir = if pkgs.stdenv.hostPlatform.isDarwin then appDir else "${config.xdg.stateHome}/gitcomet";
            in
            {
              home.file."${appDir}/themes/charcoal-grove.json".source = theme;
              home.activation.gitcometSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
                run ${lib.getExe mergeSettings} ${lib.escapeShellArg "${stateDir}/session.json"}
              '';
            }
          ))
        ]
      );
    };
}
