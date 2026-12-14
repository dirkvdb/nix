{
  lib,
  config,
  pkgs,
  ...
}:
{
  options.local.apps.element-desktop.enable = lib.mkEnableOption "Element Desktop";

  config = lib.mkIf config.local.apps.element-desktop.enable {
    environment.systemPackages = with pkgs; [
      # Electron does not auto-detect KeePassXC's Secret Service under Hyprland.
      (symlinkJoin {
        name = "element-desktop-${element-desktop.version}";
        paths = [ element-desktop ];
        inherit (element-desktop) meta;
        nativeBuildInputs = [ makeWrapper ];
        postBuild = ''
          wrapProgram "$out/bin/element-desktop" --add-flags --password-store=gnome-libsecret
        '';
      })
    ];
  };
}
