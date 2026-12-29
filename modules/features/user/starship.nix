{
  flake.modules.generic.starship =
    {
      config,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      inherit (config.local) theme;
      inherit (config.lib.stylix) colors;
      mkUserHome = mkHome user.name;
    in
    {
      config = mkUserHome {
        stylix.targets.starship.enable = false;

        # TTY-specific starship config: uses only glyphs present in the
        # ter-powerline PSF font (straight arrows U+E0B0/E0B2, basic box-drawing).
        # Fish detects TERM=linux and points STARSHIP_CONFIG here.
        home.file.".config/starship-tty.toml".text = ''
          add_newline = false
          palette = "default"

          format = "[┌](fg:separator)$status$directory$line_break[└](fg:separator)$character"

          [palettes.default]
          prompt_ok = "#${colors.base0B}"
          prompt_err = "#${colors.base08}"
          icon = "#${colors.base00}"
          background = "#${colors.base02}"
          separator = "#${colors.base03}"
          host = "#${colors.base04}"
          directory = "${theme.uiAccentColor}"
          nixshell = "#${colors.base0E}"
          gitbranch = "#${colors.base05}"
          duration = "#${colors.base0A}"
          status = "#${colors.base08}"

          [character]
          success_symbol = "[❯](fg:prompt_ok)"
          error_symbol = "[❯](fg:prompt_err)"

          [directory]
          format = "[─](fg:separator)[](fg:directory bg:background)[ $path](bg:background)[](fg:background)"
          truncate_to_repo = false
          truncation_length = 0

          [status]
          format = "[─](fg:separator)[](fg:status bg:background)[ $status](bg:background)[](fg:background)"
          pipestatus = true
          pipestatus_separator = "-"
          pipestatus_segment_format = "$status"
          pipestatus_format = "[─](fg:separator)[](fg:status bg:background)[ $pipestatus](bg:background)[](fg:background)"
          disabled = false

          [cmd_duration]
          format = "[─](fg:separator)[](fg:duration bg:background)[ $duration](bg:background)[](fg:background)"
          min_time = 1000
        '';

        programs.starship = {
          enable = true;
          settings = {
            add_newline = false;
            palette = "default";

            format = "[╭](fg:separator)$status$hostname\${custom.wsl}$directory$git_branch$nix_shell\${custom.pixi}\${custom.rust}$cmd_duration$line_break[╰](fg:separator)$character";

            palettes.default = {
              prompt_ok = "#${colors.base0B}";
              prompt_err = "#${colors.base08}";
              icon = "#${colors.base00}";
              background = "#${colors.base02}";
              separator = "#${colors.base03}";
              host = "#${colors.base04}";
              directory = "${theme.uiAccentColor}";
              nixshell = "#${colors.base0E}";
              pixishell = "#${colors.base0A}";
              rust = "#${colors.base09}";
              gitbranch = "#${colors.base05}";
              duration = "#${colors.base0A}";
              status = "#${colors.base08}";
            };

            character = {
              success_symbol = "[❯](fg:prompt_ok)";
              error_symbol = "[❯](fg:prompt_err)";
            };

            directory = {
              format = "[─](fg:separator)[](fg:directory)[](fg:icon bg:directory)[](fg:directory bg:background)[ $path](bg:background)[](fg:background)";
              truncate_to_repo = false;
              truncation_length = 0;
            };

            nix_shell = {
              format = "[─](fg:separator)[](fg:nixshell)[](fg:icon bg:nixshell)[](fg:nixshell bg:background)[ $name$state](bg:background)[](fg:background)";
              impure_msg = "";
              pure_msg = " [impure](bold green bg:background)";
              disabled = false;
            };

            custom.pixi = {
              when = ''[ -n "$PIXI_PROJECT_NAME" ]'';
              command = ''echo "$PIXI_PROJECT_NAME"'';
              format = "[─](fg:separator)[](fg:pixishell)[](fg:icon bg:pixishell)[](fg:pixishell bg:background)[ $output](bg:background)[](fg:background)";
            };

            # Show the Rust toolchain selected by devenv
            custom.rust = {
              command = "rustc --version 2>/dev/null | cut -d' ' -f2";
              when = "[ -n \"$DEVENV_ROOT\" ] && rustc --version >/dev/null 2>&1";
              format = "([─](fg:separator)[](fg:rust)[󱘗](fg:icon bg:rust)[](fg:rust bg:background)[ v$output](bg:background)[](fg:background))";
            };

            git_branch = {
              format = "[─](fg:separator)[](fg:gitbranch)[](fg:icon bg:gitbranch)[](fg:gitbranch bg:background)[ $branch](bg:background)[](fg:background)";
              style = "italic cyan";
            };

            git_status = {
              format = "[─](fg:separator)[](fg:status)[](fg:icon bg:status)[](fg:status bg:background)[ $all_status]($style)(bg:background)[](fg:background)";
              style = "cyan";
              ahead = "⇡\${count} ";
              diverged = "⇕⇡\${ahead_count}⇣\${behind_count} ";
              behind = "⇣\${count} ";
              conflicted = " ";
              up_to_date = " ";
              untracked = "? ";
              modified = " ";
              stashed = "";
              staged = "";
              renamed = "";
              deleted = "";
            };

            status = {
              format = "[─](fg:separator)[](fg:status)[](fg:icon bg:status)[](fg:status bg:background)[ $status](bg:background)[](fg:background)";
              pipestatus = true;
              pipestatus_separator = "-";
              pipestatus_segment_format = "$status";
              pipestatus_format = "[─](fg:separator)[](fg:status)[](fg:icon bg:status)[](fg:status bg:background)[ $pipestatus](bg:background)[](fg:background)";
              disabled = false;
            };

            cmd_duration = {
              format = "[─](fg:separator)[](fg:duration)[󱐋](fg:icon bg:duration)[](fg:duration bg:background)[ $duration](bg:background)[](fg:background)";
              min_time = 1000;
            };

            hostname = {
              ssh_only = true;
              format = "[─](fg:separator)[](fg:host)[󰍹](fg:icon bg:host)[](fg:host bg:background)[ $hostname](bg:background)[](fg:background)";
              disabled = false;
            };

            custom.wsl = {
              when = ''[ -n "$WSL_DISTRO_NAME" ]'';
              format = "[─](fg:separator)[](fg:host)[](fg:icon bg:host)[](fg:host bg:background)[ WSL](bg:background)[](fg:background)";
            };

            time = {
              format = "[](fg:duration)[󰥔](fg:icon bg:duration)[](fg:duration bg:background)[ $time](bg:background)[](fg:background)";
              disabled = false;
            };
          };
        };
      };
    };
}
