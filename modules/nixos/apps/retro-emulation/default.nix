{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.local.apps.retro-emulation;

  esDe = pkgs.es-de;

  eden =
    if pkgs.stdenv.hostPlatform.isx86_64 then
      pkgs.eden.overrideAttrs (old: {
        NIX_CFLAGS_COMPILE = (old.NIX_CFLAGS_COMPILE or "") + " -march=x86-64-v3";
      })
    else
      pkgs.eden;

  edenWrapped = pkgs.symlinkJoin {
    name = "eden-wrapped";
    paths = [ eden ];

    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      for bin in eden eden-cli eden-room; do
        if [ -f "$out/bin/$bin" ]; then
          wrapProgram "$out/bin/$bin" \
            --set QT_STYLE_OVERRIDE Fusion
        fi
      done

      desktopFile="$out/share/applications/dev.eden_emu.eden.desktop"
      if [ -f "$desktopFile" ]; then
        if [ -L "$desktopFile" ]; then
          rm "$desktopFile"
          cp "${eden}/share/applications/dev.eden_emu.eden.desktop" "$desktopFile"
          chmod u+w "$desktopFile"
        fi

        sed -i "s|^Exec=.*|Exec=$out/bin/eden %f|" "$desktopFile"
        sed -i "s|^TryExec=.*|TryExec=$out/bin/eden|" "$desktopFile"
      fi
    '';
  };
  dolphinEmuWrapped = pkgs.symlinkJoin {
    name = "dolphin-emu-wrapped";
    paths = [ pkgs.dolphin-emu ];

    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      for bin in dolphin-emu dolphin-emu-nogui dolphin-tool; do
        if [ -f "$out/bin/$bin" ]; then
          wrapProgram "$out/bin/$bin" \
            --set QT_STYLE_OVERRIDE Fusion \
            --set QT_SCALE_FACTOR 1.75
        fi
      done
    '';
  };
in
{

  config = lib.mkIf cfg.enable {
    local.apps.retro-emulation.fladder.enable = lib.mkDefault true;
    local.apps.retro-emulation.moonlight.enable = lib.mkDefault true;

    boot.kernelModules = [ "uhid" ];

    users.groups.uinput = { };
    users.users.${config.local.user.name}.extraGroups = [
      "input"
      "uinput"
    ];
    services.udev.extraRules = ''
      KERNEL=="uinput", MODE="0660", GROUP="uinput"
      KERNEL=="uhid", MODE="0660", GROUP="input"
    '';

    environment.systemPackages =
      lib.optionals cfg.fladder.enable [
        pkgs.fladder
      ]
      ++ [
        pkgs.ffmpeg
        esDe
        edenWrapped
        (pkgs.retroarch.withCores (
          cores:
          with cores;
          [
            snes9x
            dolphin
            beetle-psx-hw
          ]
          ++ lib.optionals (!pkgs.stdenv.hostPlatform.isAarch64) [
            ppsspp
          ]
        ))
        pkgs.retroarch-joypad-autoconfig
        dolphinEmuWrapped
      ]
      ++ lib.optionals (!pkgs.stdenv.hostPlatform.isAarch64) [
        pkgs.cemu
        pkgs.ppsspp
      ];

    services.udev.packages = [ edenWrapped ];
  };
}
