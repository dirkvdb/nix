{
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix

    inputs.stylix.nixosModules.stylix
    inputs.nixos-hardware.nixosModules.apple-t2
    inputs.nixos-hardware.nixosModules.common-cpu-intel
    inputs.nixos-hardware.nixosModules.common-gpu-intel
    inputs.nixos-hardware.nixosModules.common-pc-ssd
  ];

  config = {
    system.stateVersion = "26.05";

    stylix.enable = true;

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        libvdpau-va-gl
      ];
    };

    hardware.apple-t2.firmware.enable = true;

    hardware.intelgpu = {
      computeRuntime = "legacy";
      vaapiDriver = "intel-media-driver";
    };

    local = {
      user = {
        enable = true;
        name = "dirk";
        home-manager.enable = true;
        shell.package = pkgs.fish;
      };

      theme.preset = "everforest";

      system = {
        cpu.cores = 6;
        performance.enable = true;

        nix = {
          ld.enable = true;
        };

        boot = {
          graphical = true;
          systemd = {
            enable = true;
          };
        };

        bluetooth.enable = true;

        audio.pipewire = {
          enable = true;
        };
        network = {
          enable = true;
          hostname = "macmini";
          interface = "enp4s0";
          ethernet.enable = true;
        };

        nfs-mounts = {
          enable = true;
          presets.nas = true;
        };

        utils = {
          sysadmin = true;
        };

        fonts.enable = true;
      };

      services = {
        fwupd.enable = true;
        power-profiles-daemon.enable = true;
        ssh = {
          enable = true;
          disablePasswordAuth = true;
        };
      };

      desktop = {
        enable = true;
        displayScale = 1.666667;
        hyprland.enable = false;
        kiosk = {
          enable = true;
          hideCursor = true;
        };
      };

      apps = {
        fladder.enable = true;
        ghostty.enable = true;
        keepassxc = {
          enable = true;
          databasePaths = [
            "/nas/ssd/secrets/Desktop.kdbx"
          ];
          keyfilePath = "/nas/secrets/desktop.key";
        };
        moonlight.enable = true;
        neovim.enable = true;
        retro-emulation = {
          enable = true;
          moonlight = {
            sunshineHost = "mini.local";
            platform = "switch";
            apps = [
              {
                name = "Zelda Breath of the Wild";
                sunshineApp = "Zelda Breath of the Wild";
              }
              {
                name = "Mario Kart 8 Deluxe";
                sunshineApp = "Mario Kart 8 Deluxe";
              }
              {
                name = "Bluey";
                sunshineApp = "Bluey";
              }
            ];
          };
        };
        sops.enable = true;
        steam = {
          enable = true;
          nonSteamGames = [
            {
              name = "Fladder";
              exe = "${pkgs.fladder}/bin/Fladder";
              startDir = "/home/dirk";
            }
          ];
        };
        zed.enable = true;
      };
    };
  };
}
