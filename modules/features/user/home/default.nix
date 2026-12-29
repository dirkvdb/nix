{
  flake.modules.generic.home =
    {
      pkgs,
      lib,
      config,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless or false;

    in
    {
      options.local.home-manager = {
        standalone = lib.mkEnableOption "Use home-manager in standalone mode";

        configName = lib.mkOption {
          type = lib.types.str;
          default = user.name;
          description = "Name of the home-manager flake configuration (used in standalone mode)";
          example = "hpc";
        };
      };

      imports = [ ./_helpers/linux.nix ];

      config = mkUserHome {
        xdg.enable = true;
        xdg.mimeApps.enable = !pkgs.stdenv.hostPlatform.isDarwin;

        # Per-directory XDG config entries for dotfiles
        xdg.configFile."btop".source = ./btop;

        # Add ~/.local/bin to PATH
        home.sessionPath = [
          "${user.homeDir}/.local/bin"
        ];

        home.sessionVariables = {
          BROWSER =
            if pkgs.stdenv.hostPlatform.isLinux && (config.local.desktop.enable or false) then
              "zen-beta"
            else
              "zen";
        };

        home.packages =
          (with pkgs; [
            age
            autossh
            dua
            fd
            fzf
            gh
            lsd
            micro
            rsync
            sd
            tabiew

          ])
          ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.cpx ]
          ++ lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin) (
            with pkgs;
            [
              ec
            ]
          )
          ++ lib.optionals (!isHeadless && !pkgs.stdenv.hostPlatform.isDarwin) (
            with pkgs;
            [
              sqlitebrowser
            ]
          );

        programs = {
          git.enable = true;
          ripgrep.enable = true;
          home-manager.enable = true;

          zoxide = {
            enable = true;
            enableFishIntegration = true;
            options = [ "--cmd=cd" ];
          };

          bat = {
            enable = true;
            extraPackages = with pkgs.bat-extras; [
              batman
            ];
          };

          yazi = {
            enable = true;
            plugins = {
              git = pkgs.yaziPlugins.git;
              githead = pkgs.yaziPlugins.githead;
            };
            initLua = ''
              require("git"):setup {
                order = 1500,
              }
              require("githead"):setup({
                branch_prefix = "on",
                branch_symbol = " ",
                branch_borders = "()",
              })
            '';
            settings = {
              mgr = {
                linemode = "none";
              };
              plugin = {
                prepend_fetchers = [
                  {
                    id = "git";
                    url = "*";
                    run = "git";
                    prio = "normal";
                    group = "git";
                  }
                  {
                    id = "git";
                    url = "*/";
                    run = "git";
                    prio = "normal";
                    group = "git";
                  }
                ];
              };
            };
          };
        };
      };

    };
}
