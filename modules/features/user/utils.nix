{
  flake.modules.darwin.utils =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      withUtils = config.local.system.utils.enable;
      cfg = config.local.system.utils;
      sysadmin = [ ];
    in
    {
      config = lib.mkIf withUtils {
        environment.systemPackages =
          with pkgs;
          [
            btop
          ]
          ++ lib.optionals cfg.sysadmin sysadmin;
      };
    };

  flake.modules.nixos.utils =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.system.utils;
      hasAmdVideo = config.local.system.video.amd.enable;
      hasNvidiaVideo = config.local.system.video.nvidia.enable;
      hasDesktop = config.local.desktop.enable or false;
      supportCpuFreqUtils = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      sysadmin =
        with pkgs;
        [
          usbutils
          caligula
        ]
        ++ lib.optionals hasDesktop [
          gparted
        ];
    in
    {
      config = lib.mkIf cfg.enable {
        environment.systemPackages =
          with pkgs;
          [
            age
            lazybw
            sshfs
            tailcat
            nix-ld # required for running certain binaries not meant for NixOS
          ]
          ++ lib.optionals cfg.sysadmin sysadmin
          ++ lib.optionals (!hasAmdVideo) [
            btop
          ]
          ++ lib.optionals supportCpuFreqUtils [
            cpufrequtils
          ]
          ++ lib.optionals hasAmdVideo [
            btop-rocm
          ]
          ++ lib.optionals hasNvidiaVideo [
            nvtopPackages.nvidia
          ]
          ++ lib.optionals hasDesktop [
            mangohud
          ];
      };
    };
}
