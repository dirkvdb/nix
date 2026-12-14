{
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    inputs.stylix.darwinModules.stylix
    ../../modules/darwin/import.nix
    ../../modules/home/import.nix
  ];

  config = {
    # Fix GID mismatch for nixbld group: remove on next clean install
    ids.gids.nixbld = 350;
    system.stateVersion = 6;

    stylix = {
      enable = true;
    };

    local = {
      user = {
        enable = true;
        name = "dirk";
        home-manager.enable = true;
        shell.package = pkgs.fish;
      };

      theme.preset = "everforest";

      apps = {
        bitwarden.enable = false;
        direnv.enable = true;
        ghostty.enable = true;
        karabiner.enable = true;
        keepassxc = {
          enable = true;
          databasePaths = [
            "/Users/dirk/Secrets/Desktop.kdbx"
          ];
          keyfilePath = "/Users/dirk/.local/share/desktop.key";
        };
        localsend.enable = true;
        raycast.enable = true;
        skhd.enable = true;
      };

      tools = {
        homebrew.enable = true;
      };

      system = {
        defaults.enable = true;

        network = {
          hostname = "macbook-pro-osx";
        };

        utils = {
          sysadmin = true;
          dev = true;
        };
      };

    };

    # Create /etc/zshrc that loads the nix-darwin environment.
    programs = {
      gnupg.agent.enable = true;
      zsh.enable = true;
    };

    fonts.packages = with pkgs; [
      monaspace
      cascadia-code
      nerd-fonts.fira-code
      nerd-fonts.fira-mono
      nerd-fonts.caskaydia-mono
    ];

    homebrew = {
      onActivation.upgrade = true;

      casks = [
        # Not available for macOS in nixpkgs:
        # autodesk-fusion
        "balenaetcher"
        # bruno
        "cemu"
        "cyberduck"
        "db-browser-for-sqlite"
        "dropbox"
        "dymo-connect"
        "es-de"
        "fork"
        "garmin-express"
        "ghostty"
        "google-chrome"
        "microsoft-auto-update"
        "microsoft-excel"
        "microsoft-outlook"
        "microsoft-teams"
        "orbstack"
        "passepartout"
        "prusaslicer"
        #"qgis"
        "raycast"
        "spotify"
        "visual-studio-code"
        "whatsapp"
        "zed"
        "zen"
      ];

      brews = [
        "ocproxy"
        "openconnect"
      ];
    };
  };
}
