{
  flake.modules.nixos.desktop =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.local.desktop;
      user = config.local.user;
    in
    {
      options.local.desktop.mimeTypes = {

        fileRoller = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "application/zip"
            "application/gzip"
            "application/x-tar"
            "application/x-compressed-tar"
            "application/x-7z-compressed"
            "application/x-rar-compressed"
            "application/x-bzip2-compressed-tar"
            "application/x-xz-compressed-tar"
          ];
          description = "MIME types for which File Roller is the default handler.";
        };
      };

      config = lib.mkIf cfg.enable {
        local.apps.flea.enable = lib.mkIf cfg.noctalia.enable (lib.mkDefault true);

        # Let systemd-oomd kill the memory-hungry application cgroup before the
        # kernel has to invoke the global OOM killer, which can terminate the
        # graphical session along with the application.
        systemd.oomd = {
          enable = true;
          enableUserSlices = true;
        };

        # Enable polkit for privilege escalation
        security.polkit.enable = true;

        fonts.fontconfig = {
          enable = true;

          antialias = true;

          subpixel = {
            rgba = "none";
            lcdfilter = "none";
          };

          hinting.enable = false;
        };

        xdg.terminal-exec = {
          enable = true;
          settings = {
            default = [ "com.mitchellh.ghostty.desktop" ];
          };
        };

        qt = {
          enable = true;
          #platformTheme = "gtk2";
          #style = "adwaita-dark";
        };

        environment.systemPackages = with pkgs; [
          glib # for gsettings to work
          eyedropper
          font-manager
          gsettings-qt

          file-roller # archive manager
          notify-desktop # cmd for sending notifications
          xdg-terminal-exec
        ];

        services = {
          gvfs.enable = true;
          devmon.enable = true; # automatic device mounting daemon
          udisks2.enable = true; # DBus service that allows applications to query and manipulate storage devices
          # upower.enable = true; # D-Bus service for power management.
          # power-profiles-daemon.enable = true;
        };

        home-manager.users.${user.name} = {
          xdg.mimeApps.defaultApplications = lib.genAttrs cfg.mimeTypes.fileRoller (
            _: "org.gnome.FileRoller.desktop"
          );
        };
      };
    };
}
