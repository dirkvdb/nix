{
  flake.modules.generic.fish =
    {
      pkgs,
      config,
      lib,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      inherit (config.lib.stylix) colors;
      sopsEnabled = config.local.apps.sops.enable or false;
      isStandalone = config.local.home-manager.standalone or false;
      mkUserHome = mkHome user.name;
    in
    {
      config = mkUserHome {
        # Home Manager reapplies its Fish palette after the system Fish config.
        stylix.targets.fish.colors.override = colors.override {
          base0D = colors.base0E;
        };

        home.packages =
          with pkgs;
          [
            fzf
            fishPlugins.fzf

          ]
          ++ lib.optionals isStandalone [
            # In standalone home-manager, fish needs to be explicitly installed
            pkgs.fish
          ];

        programs.man.generateCaches = false;
        programs.fish = {
          enable = true;

          shellInit = ''
            set -g fish_greeting
            set -gx DUA_STAY_ON_FILESYSTEM true

            # In TTY (TERM=linux) use a starship config with only glyphs the
            # console font supports (straight powerline arrows, basic box-drawing).
            # Otherwise, ensure any inherited/stale STARSHIP_CONFIG is cleared so
            # the default starship config is used.
            if test "$TERM" = "linux"
                set -gx STARSHIP_CONFIG "$HOME/.config/starship-tty.toml"
            else
                set -e STARSHIP_CONFIG
            end


            ${lib.optionalString isStandalone ''
              # In standalone home-manager, ensure ~/.nix-profile/bin is in PATH
              fish_add_path --path --prepend ~/.nix-profile/bin
            ''}

            ${lib.optionalString sopsEnabled ''
              set -gx GITHUB_TOKEN (cat ${config.sops.secrets.github_token.path} | string trim)
              set -gx COPILOT_GITHUB_TOKEN (cat ${config.sops.secrets.copilot_github_token.path} | string trim)
              set -gx HOME_ASSISTANT_TOKEN (cat ${config.sops.secrets.home_assistant_api_key.path} | string trim)
            ''}

            ${lib.optionalString
              (sopsEnabled && pkgs.stdenv.hostPlatform.isx86_64 && config.sops.secrets ? xilo_push_token)
              ''
                if test -r ${config.sops.secrets.xilo_push_token.path}
                  set -gx XILO_TOKEN (cat ${config.sops.secrets.xilo_push_token.path} | string trim)
                end
              ''
            }

            # Enable vi mode
            fish_vi_key_bindings

            bind -M default ctrl-r __fzf_history_search
            bind -M insert ctrl-r __fzf_history_search
            bind -M default up '__fzf_history_search directory'
            bind -M insert up '__fzf_history_search directory'
            bind -M default k __fzf_history_search
            bind -M default j down-or-search
          '';

          interactiveShellInit = ''
            function __fzf_record_directory_history --on-event fish_preexec
              # Record the starting directory, even for commands that change it.
              if string match -q ' *' -- "$argv[1]"
                return
              end
              set -l file (__fzf_directory_history_file); or return
              if functions -q fish_should_add_to_history
                fish_should_add_to_history "$argv[1]"; or return
              end
              set -l dir (path dirname -- "$file")
              if not test -d "$dir"
                command mkdir -p -m 700 -- "$dir"; or return
              end
              printf '%s\0' "$argv[1]" >>"$file"
            end
          '';

          functions.__fzf_directory_history_file = ''
            if set -q fish_private_mode; or begin; set -q fish_history; and test -z "$fish_history"; end
              return 1
            end
            set -l state_dir "$HOME/.local/state"
            if test -n "$XDG_STATE_HOME"
              set state_dir "$XDG_STATE_HOME"
            end
            set -l key (printf '%s\0%s' "$fish_history" "$PWD" | ${lib.getExe' pkgs.coreutils "sha256sum"} | string split -f 1 ' ')
            printf '%s\n' "$state_dir/fish/fzf-directory-history/$key"
          '';

          functions.__fzf_history_search = ''
            set -l label ' Fish history '
            if test "$argv[1]" = directory
              set label ' Directory history '
            else if not set -q fish_private_mode
              history merge
            end
            begin
              if test "$argv[1]" = directory
                set -l file (__fzf_directory_history_file)
                if test -r "$file"
                  # Read newest-first and keep only the latest copy of each command.
                  ${lib.getExe' pkgs.coreutils "tac"} -s "" -- "$file" |
                    ${lib.getExe pkgs.gawk} -v 'RS=\0' -v 'ORS=\0' '!seen["x" $0]++'
                end
              else
                builtin history search --null
              end
            end | command fzf \
              --read0 --print0 --scheme=history --bind=ctrl-r:toggle-sort \
              --height=50% --layout=default --border=rounded \
              --border-label="$label" --border-label-pos=3 \
              --padding=0,1 --highlight-line --expect=tab \
              --query="$(commandline)" | begin
                # With --expect, Enter produces an empty key record before the selection.
                if read -lz key; and read -lz selected
                  commandline --replace -- "$selected"
                  if test -z "$key"
                    commandline -f execute
                    return
                  end
                end
              end
            commandline -f repaint
          '';

          shellAliases = {
            cp = lib.mkIf pkgs.stdenv.hostPlatform.isLinux "cpx";
          };

          shellAbbrs = {
            cat = "bat";
            gd = "git diff";
            gp = "git pull -r --autostash && git submodule update -r";
            gs = "git status";
            k = "kubectl";
            ll = "lsd -la";
            ls = "lsd";
            lg = "lazygit";
            dv = "zeditor .";
            man = "batman";
            nrs = "nixcfg-switch";
            update = "nixcfg-update";
            tree = "lsd --tree";
            # The zed-remote-open `zed` function runs zeditor itself outside SSH sessions.
            zed = lib.mkIf (
              (config.local.desktop.enable or false) && !config.local.apps.zedRemoteOpen.sender.enable
            ) "zeditor";
            nodenv = "direnv exec / fish --no-config";
          };

          plugins = [
            {
              name = "fzf";
              src = pkgs.fishPlugins.fzf.src;
            }
          ];
        };
      };
    };
}
